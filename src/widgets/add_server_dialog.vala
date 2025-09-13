using Gtk;

namespace SysMedicUI.Widgets {
    public class AddServerDialog : Gtk.Dialog {
        private bool is_editing = false;
        private Models.Server? editing_server = null;
        private bool using_short_link = false;

        // Form widgets
        private Gtk.Entry short_link_entry;
        private Gtk.Separator separator;
        private Gtk.Entry name_entry;
        private Gtk.Entry hostname_entry;
        private Gtk.SpinButton port_spin;
        private Gtk.Entry secret_entry;
        private Gtk.Button test_button;
        private Gtk.Button save_button;

        // Status widgets
        private Gtk.Label status_label;
        private Gtk.Spinner status_spinner;

        public signal void server_added(Models.Server server);

        public AddServerDialog(Gtk.Window parent) {
            Object(
                title: "Add Server",
                transient_for: parent,
                modal: true,
                destroy_with_parent: true,
                window_position: Gtk.WindowPosition.CENTER_ON_PARENT,
                resizable: false
            );

            setup_dialog();
            setup_form();
            connect_signals();
        }

        public void set_server(Models.Server server) {
            is_editing = true;
            editing_server = server;
            set_title("Edit Server");

            // Populate form with server data
            name_entry.set_text(server.name);
            hostname_entry.set_text(server.hostname);
            port_spin.set_value(server.port);
            secret_entry.set_text(server.api_key ?? "");

            // Focus on name field for editing
            name_entry.grab_focus();
        }

        public void set_from_url(string url) {
            short_link_entry.set_text(url);
            parse_and_populate_from_short_link();
        }

        private Models.Server? parse_sysmedic_url(string url) {
            // Handle both formats:
            // sysmedic://secret@hostname:port/
            // secret@hostname:port

            string cleaned_url = url.strip();

            // Remove sysmedic:// prefix if present
            if (cleaned_url.has_prefix("sysmedic://")) {
                cleaned_url = cleaned_url.substring(11);
            }

            string? secret = null;
            string server_part = cleaned_url;

            // Check for secret@ pattern
            if ("@" in cleaned_url) {
                var parts = cleaned_url.split("@", 2);
                if (parts.length == 2) {
                    secret = parts[0];
                    server_part = parts[1];
                }
            }

            // Remove trailing slash if present
            if (server_part.has_suffix("/")) {
                server_part = server_part.substring(0, server_part.length - 1);
            }

            // Parse hostname:port
            string hostname;
            int port = 8080; // default port matching Server model

            if (":" in server_part) {
                var host_port = server_part.split(":", 2);
                hostname = host_port[0];
                if (host_port.length > 1) {
                    port = int.parse(host_port[1]);
                    if (port <= 0 || port > 65535) {
                        port = 9093; // fallback to default
                    }
                }
            } else {
                hostname = server_part;
            }

            if (hostname.length == 0) {
                return null;
            }

            var server = new Models.Server(hostname, hostname);
            server.port = port;
            if (secret != null && secret.length > 0) {
                server.api_key = secret;
            }

            return server;
        }

        private void parse_and_populate_from_short_link() {
            var short_link = short_link_entry.get_text().strip();

            if (short_link.length == 0) {
                using_short_link = false;
                update_field_states();
                return;
            }

            var server = parse_sysmedic_url(short_link);
            if (server != null) {
                using_short_link = true;

                // Populate the individual fields
                name_entry.set_text(server.hostname); // Use hostname as default name
                hostname_entry.set_text(server.hostname);
                port_spin.set_value(server.port);
                if (server.api_key != null) {
                    secret_entry.set_text(server.api_key);
                }

                update_field_states();
                validate_form();
            } else {
                using_short_link = false;
                update_field_states();
            }
        }

        private void update_field_states() {
            // If using short link, disable individual fields
            name_entry.set_sensitive(!using_short_link);
            hostname_entry.set_sensitive(!using_short_link);
            port_spin.set_sensitive(!using_short_link);
            secret_entry.set_sensitive(!using_short_link);
        }

        private void setup_dialog() {
            set_default_size(450, -1);
            set_border_width(12);

            // Add buttons
            add_button("Cancel", Gtk.ResponseType.CANCEL);

            save_button = (Gtk.Button)add_button("Save", Gtk.ResponseType.OK);
            save_button.get_style_context().add_class("suggested-action");
            save_button.set_sensitive(false);

            // Set default response
            set_default_response(Gtk.ResponseType.OK);
        }

        private void setup_form() {
            var content_area = get_content_area();
            content_area.set_spacing(16);

            // Create form grid
            var form_grid = new Gtk.Grid();
            form_grid.set_row_spacing(12);
            form_grid.set_column_spacing(12);
            form_grid.set_margin_start(12);
            form_grid.set_margin_end(12);

            int row = 0;

            // Short Link field at the top
            var short_link_label = new Gtk.Label("Short Link:");
            short_link_label.set_halign(Gtk.Align.END);
            form_grid.attach(short_link_label, 0, row, 1, 1);

            short_link_entry = new Gtk.Entry();
            short_link_entry.set_placeholder_text("sysmedic://secret@hostname:port/ or secret@hostname:port");
            short_link_entry.set_hexpand(true);
            form_grid.attach(short_link_entry, 1, row, 1, 1);
            row++;

            // Add separator
            separator = new Gtk.Separator(Gtk.Orientation.HORIZONTAL);
            separator.set_margin_top(8);
            separator.set_margin_bottom(8);
            form_grid.attach(separator, 0, row, 2, 1);
            row++;

            // Server name
            var name_label = new Gtk.Label("Server Name:");
            name_label.set_halign(Gtk.Align.END);
            form_grid.attach(name_label, 0, row, 1, 1);

            name_entry = new Gtk.Entry();
            name_entry.set_placeholder_text("e.g., Production Database");
            name_entry.set_hexpand(true);
            form_grid.attach(name_entry, 1, row, 1, 1);
            row++;

            // Hostname/IP
            var hostname_label = new Gtk.Label("Hostname/IP:");
            hostname_label.set_halign(Gtk.Align.END);
            form_grid.attach(hostname_label, 0, row, 1, 1);

            hostname_entry = new Gtk.Entry();
            hostname_entry.set_placeholder_text("e.g., 192.168.1.100 or server.company.com");
            hostname_entry.set_hexpand(true);
            form_grid.attach(hostname_entry, 1, row, 1, 1);
            row++;

            // Port
            var port_label = new Gtk.Label("Port:");
            port_label.set_halign(Gtk.Align.END);
            form_grid.attach(port_label, 0, row, 1, 1);

            port_spin = new Gtk.SpinButton.with_range(1, 65535, 1);
            port_spin.set_value(9093);
            form_grid.attach(port_spin, 1, row, 1, 1);
            row++;

            // Secret (API Key)
            var secret_label = new Gtk.Label("Secret:");
            secret_label.set_halign(Gtk.Align.END);
            form_grid.attach(secret_label, 0, row, 1, 1);

            secret_entry = new Gtk.Entry();
            secret_entry.set_placeholder_text("Authentication secret/token");
            secret_entry.set_visibility(false);
            secret_entry.set_hexpand(true);
            form_grid.attach(secret_entry, 1, row, 1, 1);
            row++;

            content_area.pack_start(form_grid, false, false, 0);

            // Test connection section
            var test_section = create_test_section();
            content_area.pack_start(test_section, false, false, 0);

            // Help text
            var help_label = new Gtk.Label("Note: Use either the Short Link or fill in the individual fields below. Secret is optional for API authentication.");
            help_label.get_style_context().add_class("dim-label");
            help_label.set_line_wrap(true);
            help_label.set_max_width_chars(50);
            help_label.set_margin_top(8);
            content_area.pack_start(help_label, false, false, 0);

            content_area.show_all();
        }

        private Gtk.Widget create_test_section() {
            var test_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
            test_box.set_margin_top(16);

            // Test connection header
            var test_header_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);

            var test_header = new Gtk.Label("Connection Test");
            test_header.get_style_context().add_class("heading");
            test_header.set_halign(Gtk.Align.START);
            test_header_box.pack_start(test_header, false, false, 0);

            test_button = new Gtk.Button.with_label("Test Connection");
            test_button.get_style_context().add_class("flat");
            test_button.set_halign(Gtk.Align.END);
            test_header_box.pack_end(test_button, false, false, 0);

            test_box.pack_start(test_header_box, false, false, 0);

            // Status area
            var status_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);

            status_spinner = new Gtk.Spinner();
            status_spinner.set_size_request(16, 16);
            status_box.pack_start(status_spinner, false, false, 0);

            status_label = new Gtk.Label("Click 'Test Connection' to verify server connectivity");
            status_label.get_style_context().add_class("dim-label");
            status_label.set_halign(Gtk.Align.START);
            status_label.set_line_wrap(true);
            status_label.set_max_width_chars(40);
            status_box.pack_start(status_label, true, true, 0);

            test_box.pack_start(status_box, false, false, 0);

            return test_box;
        }

        private void connect_signals() {
            // Short link parsing
            short_link_entry.changed.connect(() => {
                parse_and_populate_from_short_link();
                validate_form();
            });

            // Form validation for individual fields
            name_entry.changed.connect(() => {
                if (!using_short_link) {
                    validate_form();
                }
            });

            hostname_entry.changed.connect(() => {
                if (!using_short_link) {
                    validate_form();
                    update_url_preview();
                }
            });

            port_spin.value_changed.connect(() => {
                if (!using_short_link) {
                    validate_form();
                    update_url_preview();
                }
            });

            // Detect when user starts typing in individual fields
            name_entry.focus_in_event.connect(() => {
                if (using_short_link) {
                    short_link_entry.set_text("");
                    using_short_link = false;
                    update_field_states();
                }
                return false;
            });

            hostname_entry.focus_in_event.connect(() => {
                if (using_short_link) {
                    short_link_entry.set_text("");
                    using_short_link = false;
                    update_field_states();
                }
                return false;
            });

            port_spin.focus_in_event.connect(() => {
                if (using_short_link) {
                    short_link_entry.set_text("");
                    using_short_link = false;
                    update_field_states();
                }
                return false;
            });

            secret_entry.focus_in_event.connect(() => {
                if (using_short_link) {
                    short_link_entry.set_text("");
                    using_short_link = false;
                    update_field_states();
                }
                return false;
            });

            // Test connection
            test_button.clicked.connect(test_connection);

            // Enter key handling
            short_link_entry.activate.connect(() => {
                if (save_button.get_sensitive()) {
                    response(Gtk.ResponseType.OK);
                }
            });

            name_entry.activate.connect(() => {
                if (save_button.get_sensitive()) {
                    response(Gtk.ResponseType.OK);
                }
            });

            hostname_entry.activate.connect(() => {
                if (save_button.get_sensitive()) {
                    response(Gtk.ResponseType.OK);
                }
            });

            // Dialog responses
            response.connect((response_id) => {
                if (response_id == Gtk.ResponseType.OK) {
                    save_server();
                } else {
                    destroy();
                }
            });

            // Initial validation
            validate_form();
        }

        private void validate_form() {
            bool valid = false;

            if (using_short_link) {
                // For short link, just check if it's parseable
                var short_link = short_link_entry.get_text().strip();
                var server = parse_sysmedic_url(short_link);
                valid = (server != null);
            } else {
                // Check individual fields
                valid = true;

                // Check required fields
                if (name_entry.get_text().strip().length == 0) {
                    valid = false;
                }

                if (hostname_entry.get_text().strip().length == 0) {
                    valid = false;
                }

                if (port_spin.get_value() <= 0 || port_spin.get_value() > 65535) {
                    valid = false;
                }
            }

            save_button.set_sensitive(valid);
        }

        private void update_url_preview() {
            var hostname = hostname_entry.get_text().strip();
            if (hostname.length == 0) return;

            var port = (int)port_spin.get_value();
            var url = @"http://$hostname:$port";

            hostname_entry.set_tooltip_text(@"Server URL: $url");
        }

        private void test_connection() {
            string hostname;
            int port;
            string? secret = null;

            if (using_short_link) {
                var server = parse_sysmedic_url(short_link_entry.get_text().strip());
                if (server == null) {
                    show_status("Invalid short link format", StatusType.ERROR);
                    return;
                }
                hostname = server.hostname;
                port = server.port;
                secret = server.api_key;
            } else {
                hostname = hostname_entry.get_text().strip();
                port = (int)port_spin.get_value();
                var secret_text = secret_entry.get_text().strip();
                if (secret_text.length > 0) {
                    secret = secret_text;
                }
            }

            if (hostname.length == 0) {
                show_status("Please enter a hostname first", StatusType.ERROR);
                return;
            }

            test_button.set_sensitive(false);
            show_status("Testing WebSocket connection...", StatusType.TESTING);

            // Create temporary server for testing
            var test_server = new Models.Server("Test", hostname);
            test_server.port = port;
            if (secret != null) {
                test_server.api_key = secret;
            }

            // Test WebSocket connection
            test_websocket_connection.begin(test_server);
        }

        private async void test_websocket_connection(Models.Server test_server) {
            try {
                var websocket_client = new Services.WebSocketClient(test_server);
                var success = yield websocket_client.connect_websocket(false);

                test_button.set_sensitive(true);

                if (success) {
                    show_status("WebSocket connection successful! Server is reachable.", StatusType.SUCCESS);
                    websocket_client.disconnect_websocket();
                } else {
                    show_status("WebSocket connection failed: Could not connect to ws://" +
                               test_server.hostname + ":" + test_server.port.to_string() + "/", StatusType.ERROR);
                }

            } catch (Error e) {
                test_button.set_sensitive(true);
                show_status("Connection failed: " + e.message, StatusType.ERROR);
            }
        }

        private enum StatusType {
            TESTING,
            SUCCESS,
            ERROR,
            INFO
        }

        private void show_status(string message, StatusType type) {
            status_label.set_text(message);

            // Remove existing style classes
            status_label.get_style_context().remove_class("dim-label");
            status_label.get_style_context().remove_class("server-online");
            status_label.get_style_context().remove_class("server-error");

            switch (type) {
                case StatusType.TESTING:
                    status_spinner.start();
                    status_spinner.show();
                    status_label.get_style_context().add_class("dim-label");
                    break;

                case StatusType.SUCCESS:
                    status_spinner.stop();
                    status_spinner.hide();
                    status_label.get_style_context().add_class("server-online");
                    break;

                case StatusType.ERROR:
                    status_spinner.stop();
                    status_spinner.hide();
                    status_label.get_style_context().add_class("server-error");
                    break;

                case StatusType.INFO:
                default:
                    status_spinner.stop();
                    status_spinner.hide();
                    status_label.get_style_context().add_class("dim-label");
                    break;
            }
        }

        private void save_server() {
            Models.Server server;

            if (using_short_link) {
                var parsed_server = parse_sysmedic_url(short_link_entry.get_text().strip());
                if (parsed_server == null) {
                    return; // This shouldn't happen due to validation
                }

                if (is_editing && editing_server != null) {
                    server = editing_server;
                    server.name = parsed_server.hostname; // Use hostname as name
                    server.hostname = parsed_server.hostname;
                    server.port = parsed_server.port;
                    server.api_key = parsed_server.api_key;
                } else {
                    server = parsed_server;
                    server.name = parsed_server.hostname; // Use hostname as name
                }
            } else {
                var name = name_entry.get_text().strip();
                var hostname = hostname_entry.get_text().strip();
                var port = (int)port_spin.get_value();

                if (is_editing && editing_server != null) {
                    server = editing_server;
                } else {
                    server = new Models.Server(name, hostname);
                }

                server.name = name;
                server.hostname = hostname;
                server.port = port;

                // Set secret (API key)
                var secret = secret_entry.get_text().strip();
                if (secret.length > 0) {
                    server.api_key = secret;
                } else {
                    server.api_key = null;
                }
            }

            server_added(server);
            destroy();
        }

        public override void destroy() {
            status_spinner.stop();
            base.destroy();
        }
    }
}
