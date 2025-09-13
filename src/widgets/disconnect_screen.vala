using Gtk;
using GLib;

namespace SysMedicUI.Widgets {
    public class DisconnectScreen : Gtk.Box {
        public Models.Server server;
        private Services.WebSocketManager websocket_manager;

        // UI Elements
        private Gtk.Image connection_icon;
        private Gtk.Label title_label;
        private Gtk.Label status_label;
        private Gtk.Button reconnect_button;
        private Gtk.Spinner connecting_spinner;
        private Gtk.Box button_box;
        private Gtk.Button close_button;

        // State tracking to prevent unnecessary UI updates
        private string last_displayed_state = "";
        private bool is_connecting = false;
        private uint update_timeout = 0;
        private bool is_updating_ui = false;

        public signal void reconnect_requested(Models.Server server);
        public signal void close_requested();

        public DisconnectScreen(Models.Server server, Services.WebSocketManager websocket_manager) {
            Object(orientation: Gtk.Orientation.VERTICAL, spacing: 24);
            this.server = server;
            this.websocket_manager = websocket_manager;

            debug("=== DISCONNECT SCREEN CREATED ===");
            debug("Server: %s (ID: %s)", server.name, server.id);
            debug("Server status: %s", server.status.to_string());

            setup_ui();
            connect_signals();
            update_for_server_state();

            set_halign(Gtk.Align.CENTER);
            set_valign(Gtk.Align.CENTER);
            set_margin_start(48);
            set_margin_end(48);
            set_margin_top(48);
            set_margin_bottom(48);
        }

        private void setup_ui() {
            get_style_context().add_class("disconnect-screen");

            // Main content container
            var content_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 24);
            content_box.set_halign(Gtk.Align.CENTER);
            content_box.set_valign(Gtk.Align.CENTER);

            // Connection icon
            connection_icon = new Gtk.Image.from_icon_name("network-error-symbolic", Gtk.IconSize.DIALOG);
            connection_icon.get_style_context().add_class("connection-icon");
            connection_icon.set_pixel_size(64);
            content_box.pack_start(connection_icon, false, false, 0);

            // Title
            title_label = new Gtk.Label("Connection Issue");
            title_label.get_style_context().add_class("connection-title");
            title_label.set_markup("<span size='x-large' weight='bold'>Connection Issue</span>");
            content_box.pack_start(title_label, false, false, 0);

            // Status message
            status_label = new Gtk.Label("Unable to connect to the server");
            status_label.get_style_context().add_class("connection-status");
            status_label.set_line_wrap(true);
            status_label.set_max_width_chars(50);
            status_label.set_justify(Gtk.Justification.CENTER);
            content_box.pack_start(status_label, false, false, 0);

            // Server details box
            var server_info_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
            server_info_box.get_style_context().add_class("server-info");

            var server_name_label = new Gtk.Label(server.name);
            server_name_label.get_style_context().add_class("server-name");
            server_name_label.set_markup("<span weight='bold'>%s</span>".printf(GLib.Markup.escape_text(server.name)));
            server_info_box.pack_start(server_name_label, false, false, 0);

            var server_address_label = new Gtk.Label("%s:%d".printf(server.hostname, server.port));
            server_address_label.get_style_context().add_class("server-address");
            server_info_box.pack_start(server_address_label, false, false, 0);

            content_box.pack_start(server_info_box, false, false, 0);

            // Connecting spinner (hidden by default)
            connecting_spinner = new Gtk.Spinner();
            connecting_spinner.set_size_request(32, 32);
            connecting_spinner.set_no_show_all(true);
            content_box.pack_start(connecting_spinner, false, false, 0);

            // Button box
            button_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 12);
            button_box.set_halign(Gtk.Align.CENTER);

            // Reconnect button
            reconnect_button = new Gtk.Button.with_label("Reconnect");
            reconnect_button.get_style_context().add_class("suggested-action");
            reconnect_button.set_size_request(120, -1);
            button_box.pack_start(reconnect_button, false, false, 0);

            // Close button
            close_button = new Gtk.Button.with_label("Close");
            close_button.set_size_request(120, -1);
            button_box.pack_start(close_button, false, false, 0);

            content_box.pack_start(button_box, false, false, 0);

            pack_start(content_box, true, true, 0);
        }

        private void connect_signals() {
            reconnect_button.clicked.connect(() => {
                if (!is_connecting) {
                    start_reconnection();
                }
            });

            close_button.clicked.connect(() => {
                close_requested();
            });

            // Monitor server status changes
            server.notify["status"].connect(() => {
                update_for_server_state();
            });

            // Listen for successful connections to reset state
            websocket_manager.server_connected.connect((connected_server) => {
                if (connected_server.id == server.id) {
                    debug("Server %s connected, resetting disconnect screen state", server.name);
                    is_connecting = false;
                }
            });

            // Listen for connection errors
            websocket_manager.connection_error.connect((error_server, error_message) => {
                if (error_server.id == server.id && is_connecting) {
                    debug("Connection error for %s: %s", server.name, error_message);
                    is_connecting = false;
                    update_for_server_state();
                }
            });
        }

        private void start_reconnection() {
            debug("Manual reconnection started for %s", server.name);
            is_connecting = true;
            update_ui_for_connecting_state();

            // Call WebSocket manager to perform the actual reconnection
            websocket_manager.reconnect_server(server);
            reconnect_requested(server);

            // Set a timeout to reset connecting state if it takes too long
            Timeout.add_seconds(10, () => {
                if (is_connecting) {
                    debug("Reconnection timeout for %s", server.name);
                    is_connecting = false;
                    update_for_server_state();
                }
                return false;
            });
        }

        private void update_ui_for_connecting_state() {
            // Update icon and title
            connection_icon.set_from_icon_name("network-wireless-acquiring-symbolic", Gtk.IconSize.DIALOG);
            title_label.set_markup("<span size='x-large' weight='bold'>Connecting...</span>");
            status_label.set_text("Attempting to establish connection...");

            // Show spinner and disable reconnect button
            connecting_spinner.show();
            connecting_spinner.start();
            reconnect_button.set_sensitive(false);
            reconnect_button.set_label("Connecting...");

            last_displayed_state = "connecting";
        }

        private void update_ui_for_disconnected_state() {
            var client = websocket_manager.get_client(server);
            var ws_state = client != null ? client.get_state() : Services.WebSocketState.DISCONNECTED;

            // Update icon and title based on specific error state
            if (server.status == Models.ServerStatus.ERROR || ws_state == Services.WebSocketState.ERROR) {
                connection_icon.set_from_icon_name("dialog-error-symbolic", Gtk.IconSize.DIALOG);
                title_label.set_markup("<span size='x-large' weight='bold'>Connection Error</span>");

                // Show specific error message if available
                string error_msg = server.last_error ?? "Unable to establish connection";
                status_label.set_text(error_msg);
            } else {
                connection_icon.set_from_icon_name("network-error-symbolic", Gtk.IconSize.DIALOG);
                title_label.set_markup("<span size='x-large' weight='bold'>Connection Lost</span>");
                status_label.set_text("Connection to the server was lost");
            }

            // Hide spinner and enable reconnect button
            connecting_spinner.stop();
            connecting_spinner.hide();
            reconnect_button.set_sensitive(true);
            reconnect_button.set_label("Reconnect");

            last_displayed_state = "disconnected";
        }

        public void update_for_server_state() {
            debug("=== DISCONNECT SCREEN UPDATE FOR SERVER STATE ===");
            debug("Screen created for server: %s (ID: %s)", server.name, server.id);
            debug("Current server status: %s", server.status.to_string());

            // Prevent overlapping updates
            if (is_updating_ui) {
                debug("-> UI update already in progress, deferring");
                return;
            }

            // Cancel any pending update
            if (update_timeout != 0) {
                Source.remove(update_timeout);
                update_timeout = 0;
            }

            // Add small delay to batch rapid updates
            update_timeout = Timeout.add(50, () => {
                perform_ui_update();
                update_timeout = 0;
                return false;
            });
        }

        private void perform_ui_update() {
            if (is_updating_ui) {
                return;
            }

            is_updating_ui = true;

            var client = websocket_manager.get_client(server);
            var ws_state = client != null ? client.get_state() : Services.WebSocketState.DISCONNECTED;

            debug("WebSocket client exists: %s", (client != null).to_string());
            debug("WebSocket state: %s", ws_state.to_string());

            // Determine current state
            string current_state = "";
            if (is_connecting && (ws_state == Services.WebSocketState.CONNECTING ||
                                 server.status == Models.ServerStatus.CONNECTING)) {
                current_state = "connecting";
                debug("-> State determined as: connecting");
            } else {
                current_state = "disconnected";
                debug("-> State determined as: disconnected");
                // Reset connecting flag if we're no longer in a connecting state
                if (is_connecting) {
                    debug("-> Resetting is_connecting flag");
                    is_connecting = false;
                }
            }

            // Only update UI if state has actually changed
            if (current_state == last_displayed_state) {
                debug("-> No UI update needed, state unchanged: %s", current_state);
                is_updating_ui = false;
                return;
            }

            debug("Updating disconnect screen UI for %s: %s -> %s",
                  server.name, last_displayed_state, current_state);

            // Apply appropriate UI state
            if (current_state == "connecting") {
                update_ui_for_connecting_state();
            } else {
                update_ui_for_disconnected_state();
            }

            is_updating_ui = false;
        }

        public void reset_connection_state() {
            is_connecting = false;
            last_displayed_state = "";
            is_updating_ui = false;

            // Cancel any pending updates
            if (update_timeout != 0) {
                Source.remove(update_timeout);
                update_timeout = 0;
            }

            update_for_server_state();
        }

        public override void dispose() {
            // Clean up any running spinners
            if (connecting_spinner != null) {
                connecting_spinner.stop();
            }

            // Cancel any pending updates
            if (update_timeout != 0) {
                Source.remove(update_timeout);
                update_timeout = 0;
            }

            base.dispose();
        }
    }
}
