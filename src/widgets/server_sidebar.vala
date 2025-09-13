using Gtk;
using Gee;

namespace SysMedicUI.Widgets {
    public class ServerSidebar : Gtk.Box {
        private Services.ServerManager server_manager;
        private Gtk.ListBox server_list;
        private Gtk.SearchEntry search_entry;
        private ArrayList<ServerListItem> server_items;
        private Models.Server? selected_server = null;
        private Gtk.Button remove_button;
        private Gtk.Label stats_label;

        public signal void server_selected(Models.Server server);
        public signal void server_refresh_requested(Models.Server server);
        public signal void server_connect_requested(Models.Server server);
        public signal void server_disconnect_requested(Models.Server server);

        public ServerSidebar(Services.ServerManager server_manager) {
            Object(orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            this.server_manager = server_manager;
            this.server_items = new ArrayList<ServerListItem>();

            get_style_context().add_class("sidebar");
            setup_widgets();
            connect_signals();
            load_servers();
        }

        private void setup_widgets() {
            // Header
            var header_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
            header_box.set_margin_top(12);
            header_box.set_margin_bottom(12);
            header_box.set_margin_start(12);
            header_box.set_margin_end(12);

            var title_label = new Gtk.Label("Servers");
            title_label.get_style_context().add_class("heading");
            title_label.set_halign(Gtk.Align.START);
            header_box.pack_start(title_label, true, true, 0);

            // Remove server button
            remove_button = new Gtk.Button.from_icon_name("list-remove-symbolic", Gtk.IconSize.BUTTON);
            remove_button.set_tooltip_text("Remove selected server (Delete)");
            remove_button.get_style_context().add_class("flat");
            remove_button.set_sensitive(false);
            remove_button.clicked.connect(() => {
                if (selected_server != null) {
                    remove_server_confirm(selected_server);
                }
            });
            header_box.pack_end(remove_button, false, false, 0);

            // Add server button
            var add_button = new Gtk.Button.from_icon_name("list-add-symbolic", Gtk.IconSize.BUTTON);
            add_button.set_tooltip_text("Add new server (Ctrl+N)");
            add_button.get_style_context().add_class("flat");
            add_button.clicked.connect(() => {
                var dialog = new AddServerDialog((Gtk.Window)get_toplevel());
                dialog.server_added.connect((server) => {
                    server_manager.add_server(server);
                });
                dialog.show();
            });
            header_box.pack_end(add_button, false, false, 0);

            pack_start(header_box, false, false, 0);

            // Search entry
            search_entry = new Gtk.SearchEntry();
            search_entry.set_placeholder_text("Search servers...");
            search_entry.set_margin_start(12);
            search_entry.set_margin_end(12);
            search_entry.set_margin_bottom(6);
            search_entry.search_changed.connect(filter_servers);
            pack_start(search_entry, false, false, 0);

            // Server list
            server_list = new Gtk.ListBox();
            server_list.set_selection_mode(Gtk.SelectionMode.SINGLE);
            server_list.get_style_context().add_class("server-list");

            // No automatic sorting - maintain server order as added by user
            // This prevents items from jumping around when connection status changes

            // Custom filtering
            server_list.set_filter_func((row) => {
                var item = (ServerListItem)row;
                var search_text = search_entry.get_text().down();

                if (search_text.length == 0) return true;

                return item.server.name.down().contains(search_text) ||
                       item.server.hostname.down().contains(search_text);
            });

            var scrolled = new Gtk.ScrolledWindow(null, null);
            scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
            scrolled.add(server_list);
            pack_start(scrolled, true, true, 0);

            // Status bar
            var status_box = create_status_bar();
            pack_end(status_box, false, false, 0);
        }

        private Gtk.Widget create_status_bar() {
            var status_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 6);
            status_box.set_margin_top(6);
            status_box.set_margin_bottom(12);
            status_box.set_margin_start(12);
            status_box.set_margin_end(12);

            var separator = new Gtk.Separator(Gtk.Orientation.HORIZONTAL);
            status_box.pack_start(separator, false, false, 0);

            stats_label = new Gtk.Label("");
            stats_label.get_style_context().add_class("dim-label");
            stats_label.set_halign(Gtk.Align.START);
            stats_label.set_markup("<small>Loading servers...</small>");
            status_box.pack_start(stats_label, false, false, 0);

            // Update stats when servers change
            server_manager.server_added.connect(() => update_status_bar(stats_label));
            server_manager.server_removed.connect(() => update_status_bar(stats_label));
            server_manager.server_updated.connect(() => update_status_bar(stats_label));

            // Update stats when server status changes (this was missing!)
            server_manager.current_server_changed.connect(() => update_status_bar(stats_label));

            update_status_bar(stats_label);

            return status_box;
        }



        private void update_status_bar(Gtk.Label stats_label) {
            var total = server_manager.get_server_count();
            var online = server_manager.get_online_server_count();
            var alerts = server_manager.get_servers_with_alerts().size;

            var status_text = "<small>%d servers, %d online".printf(total, online);
            if (alerts > 0) {
                status_text += ", %d with alerts".printf(alerts);
            }
            status_text += "</small>";

            stats_label.set_markup(status_text);
        }

        private void connect_signals() {
            server_list.row_selected.connect((row) => {
                if (row != null) {
                    var item = (ServerListItem)row;
                    selected_server = item.server;
                    server_selected(item.server);

                    // Enable remove button when server is selected
                    remove_button.set_sensitive(true);
                } else {
                    selected_server = null;

                    // Disable remove button when no server is selected
                    remove_button.set_sensitive(false);
                }
            });

            server_manager.server_added.connect((server) => {
                add_server_item(server);
            });

            server_manager.server_removed.connect((server) => {
                remove_server_item(server);
            });

            server_manager.server_updated.connect((server) => {
                update_server_item(server);
            });
        }

        private void load_servers() {
            var servers = server_manager.get_servers();
            foreach (var server in servers) {
                add_server_item(server);
            }

            // Select first server if available
            if (servers.size > 0) {
                Idle.add(() => {
                    var first_row = server_list.get_row_at_index(0);
                    if (first_row != null) {
                        server_list.select_row(first_row);
                    }
                    return false;
                });
            }
        }

        private void add_server_item(Models.Server server) {
            var item = new ServerListItem(server);
            server_items.add(item);
            server_list.add(item);
            item.show_all();

            // Connect context menu
            item.remove_requested.connect(() => {
                remove_server_confirm(server);
            });

            item.edit_requested.connect(() => {
                edit_server(server);
            });

            item.refresh_requested.connect(() => {
                refresh_server(server);
            });

            item.connect_requested.connect((srv) => {
                server_connect_requested(srv);
            });

            item.disconnect_requested.connect((srv) => {
                server_disconnect_requested(srv);
            });
        }

        private void remove_server_item(Models.Server server) {
            ServerListItem? item_to_remove = null;
            foreach (var item in server_items) {
                if (item.server == server) {
                    item_to_remove = item;
                    break;
                }
            }

            if (item_to_remove != null) {
                server_items.remove(item_to_remove);
                server_list.remove(item_to_remove);
            }
        }

        public void update_server_item(Models.Server server) {
            foreach (var item in server_items) {
                if (item.server == server) {
                    item.update_display();
                    break;
                }
            }

            // Re-sort the list
            server_list.invalidate_sort();

            // Update status bar to reflect any status changes
            if (stats_label != null) {
                update_status_bar(stats_label);
            }
        }

        private void filter_servers() {
            server_list.invalidate_filter();
        }

        public void select_server(Models.Server server) {
            foreach (var item in server_items) {
                if (item.server == server) {
                    server_list.select_row(item);
                    break;
                }
            }
        }

        public void clear_selection() {
            server_list.unselect_all();
            selected_server = null;
            remove_button.set_sensitive(false);
        }

        private void remove_server_confirm(Models.Server server) {
            var dialog = new Gtk.MessageDialog(
                (Gtk.Window)get_toplevel(),
                Gtk.DialogFlags.MODAL,
                Gtk.MessageType.QUESTION,
                Gtk.ButtonsType.YES_NO,
                "Remove server '%s'?", server.name
            );

            dialog.secondary_text = "This will permanently remove the server from your list. This action cannot be undone.";
            dialog.response.connect((response_id) => {
                if (response_id == Gtk.ResponseType.YES) {
                    server_manager.remove_server(server);
                }
                dialog.destroy();
            });

            dialog.show();
        }

        private void edit_server(Models.Server server) {
            var dialog = new AddServerDialog((Gtk.Window)get_toplevel());
            dialog.set_server(server);
            dialog.server_added.connect((updated_server) => {
                // Update the existing server with new details
                server.name = updated_server.name;
                server.hostname = updated_server.hostname;
                server.port = updated_server.port;
                server.username = updated_server.username;
                server.password = updated_server.password;
                server.api_key = updated_server.api_key;
                server.use_ssl = updated_server.use_ssl;
                server.timeout_seconds = updated_server.timeout_seconds;

                server_manager.update_server(server);
            });
            dialog.show();
        }

        private void refresh_server(Models.Server server) {
            // Emit signal to let main window handle refresh via WebSocket
            server_refresh_requested(server);
        }
    }

    private class ServerListItem : Gtk.ListBoxRow {
        public Models.Server server { get; private set; }
        private Gtk.Box main_box;
        private Gtk.Image status_icon;
        private Gtk.Label name_label;
        private Gtk.Label hostname_label;
        private Gtk.Label status_label;
        private Gtk.Image alert_icon;
        private Gtk.Button action_button;

        public signal void remove_requested();
        public signal void edit_requested();
        public signal void connect_requested(Models.Server server);
        public signal void disconnect_requested(Models.Server server);
        public signal void refresh_requested();

        public ServerListItem(Models.Server server) {
            this.server = server;
            setup_widgets();
            setup_context_menu();
            update_display();
        }

        private void setup_widgets() {
            get_style_context().add_class("server-list-item");
            set_margin_top(2);
            set_margin_bottom(2);
            set_margin_start(6);
            set_margin_end(6);

            main_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
            main_box.set_margin_top(8);
            main_box.set_margin_bottom(8);
            main_box.set_margin_start(8);
            main_box.set_margin_end(8);

            // Status icon
            status_icon = new Gtk.Image.from_icon_name("network-server-symbolic", Gtk.IconSize.BUTTON);
            main_box.pack_start(status_icon, false, false, 0);

            // Server info
            var info_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 2);

            name_label = new Gtk.Label("");
            name_label.set_halign(Gtk.Align.START);
            name_label.get_style_context().add_class("server-name");
            info_box.pack_start(name_label, false, false, 0);

            hostname_label = new Gtk.Label("");
            hostname_label.set_halign(Gtk.Align.START);
            hostname_label.get_style_context().add_class("dim-label");
            info_box.pack_start(hostname_label, false, false, 0);

            status_label = new Gtk.Label("");
            status_label.set_halign(Gtk.Align.START);
            status_label.get_style_context().add_class("dim-label");
            info_box.pack_start(status_label, false, false, 0);

            main_box.pack_start(info_box, true, true, 0);

            // Disconnect indicator
            // Action button (play/stop)
            action_button = new Gtk.Button();
            action_button.set_relief(Gtk.ReliefStyle.NONE);
            action_button.get_style_context().add_class("flat");
            action_button.set_size_request(32, 32);

            action_button.clicked.connect(() => {
                if (server.status == Models.ServerStatus.ONLINE) {
                    disconnect_requested(server);
                } else {
                    connect_requested(server);
                }
            });

            main_box.pack_end(action_button, false, false, 0);

            // Alert icon
            alert_icon = new Gtk.Image.from_icon_name("dialog-warning-symbolic", Gtk.IconSize.BUTTON);
            alert_icon.set_tooltip_text("Server has unresolved alerts");
            main_box.pack_end(alert_icon, false, false, 0);

            add(main_box);
        }

        private void setup_context_menu() {
            var gesture = new Gtk.GestureMultiPress(this);
            gesture.set_button(3); // Right click

            gesture.pressed.connect((n_press, x, y) => {
                if (n_press == 1) {
                    show_context_menu(x, y);
                }
            });
        }

        private void show_context_menu(double x, double y) {
            var menu = new Gtk.Menu();

            var refresh_item = new Gtk.MenuItem.with_label("Refresh");
            refresh_item.set_tooltip_text("Refresh server status (F5)");
            refresh_item.activate.connect(() => refresh_requested());
            menu.append(refresh_item);

            var edit_item = new Gtk.MenuItem.with_label("Edit...");
            edit_item.set_tooltip_text("Edit server settings");
            edit_item.activate.connect(() => edit_requested());
            menu.append(edit_item);

            menu.append(new Gtk.SeparatorMenuItem());

            var remove_item = new Gtk.MenuItem.with_label("Remove");
            remove_item.set_tooltip_text("Remove server (Delete or Ctrl+D)");
            remove_item.activate.connect(() => remove_requested());
            menu.append(remove_item);

            menu.show_all();
            menu.popup_at_pointer(null);
        }

        public void update_display() {
            name_label.set_text(server.name);
            hostname_label.set_markup("<small>%s:%d</small>".printf(server.hostname, server.port));

            // Update status label with connection info including version
            string status_text = get_enhanced_status_text();
            status_label.set_markup("<small>%s</small>".printf(status_text));

            // Update status icon and styling
            switch (server.status) {
                case Models.ServerStatus.ONLINE:
                    status_icon.set_from_icon_name("network-server-symbolic", Gtk.IconSize.BUTTON);
                    status_icon.get_style_context().remove_class("server-offline");
                    status_icon.get_style_context().remove_class("server-error");
                    status_icon.get_style_context().add_class("server-online");
                    update_action_button();
                    break;
                case Models.ServerStatus.OFFLINE:
                    status_icon.set_from_icon_name("network-offline-symbolic", Gtk.IconSize.BUTTON);
                    status_icon.get_style_context().remove_class("server-online");
                    status_icon.get_style_context().remove_class("server-error");
                    status_icon.get_style_context().add_class("server-error");
                    update_action_button();
                    break;
                case Models.ServerStatus.ERROR:
                    status_icon.set_from_icon_name("network-error-symbolic", Gtk.IconSize.BUTTON);
                    status_icon.get_style_context().remove_class("server-online");
                    status_icon.get_style_context().remove_class("server-offline");
                    status_icon.get_style_context().add_class("server-error");
                    update_action_button();
                    break;
                case Models.ServerStatus.CONNECTING:
                    status_icon.set_from_icon_name("network-wireless-acquiring-symbolic", Gtk.IconSize.BUTTON);
                    update_action_button();
                    break;
            }

            // Show/hide alert icon
            if (server.unresolved_alerts > 0) {
                alert_icon.show();
                alert_icon.set_tooltip_text("%d unresolved alert%s".printf(
                    server.unresolved_alerts,
                    server.unresolved_alerts == 1 ? "" : "s"
                ));
            } else {
                alert_icon.hide();
            }

            // Update row styling based on system status if available
            get_style_context().remove_class("server-status-light");
            get_style_context().remove_class("server-status-medium");
            get_style_context().remove_class("server-status-heavy");

            if (server.current_metrics != null) {
                switch (server.current_metrics.status) {
                    case Models.SystemStatus.LIGHT:
                        get_style_context().add_class("server-status-light");
                        break;
                    case Models.SystemStatus.MEDIUM:
                        get_style_context().add_class("server-status-medium");
                        break;
                    case Models.SystemStatus.HEAVY:
                        get_style_context().add_class("server-status-heavy");
                        break;
                }
            }
        }

        private void update_action_button() {
            string icon_name;
            string tooltip_text;
            bool sensitive = true;

            switch (server.status) {
                case Models.ServerStatus.ONLINE:
                    icon_name = "media-playback-stop-symbolic";
                    tooltip_text = @"Disconnect from $(server.name)";
                    break;
                case Models.ServerStatus.OFFLINE:
                case Models.ServerStatus.ERROR:
                    icon_name = "media-playback-start-symbolic";
                    tooltip_text = @"Connect to $(server.name)";
                    break;
                case Models.ServerStatus.CONNECTING:
                    icon_name = "media-playback-start-symbolic";
                    tooltip_text = @"Connecting to $(server.name)...";
                    sensitive = false;
                    break;
                default:
                    icon_name = "media-playback-start-symbolic";
                    tooltip_text = @"Connect to $(server.name)";
                    break;
            }

            var image = new Gtk.Image.from_icon_name(icon_name, Gtk.IconSize.BUTTON);
            action_button.set_image(image);
            action_button.set_tooltip_text(tooltip_text);
            action_button.set_sensitive(sensitive);
        }

        private string get_enhanced_status_text() {
            switch (server.status) {
                case Models.ServerStatus.ONLINE:
                    // Get server version from current metrics if available
                    string version = "Unknown";
                    if (server.current_metrics != null && server.current_metrics.os_version != null) {
                        var os_version = server.current_metrics.os_version;
                        if (os_version.has_prefix("SysMedic ")) {
                            // Extract version from "SysMedic X.Y.Z" format
                            version = os_version.substring(9); // Remove "SysMedic " prefix
                        } else if (os_version != "Unknown") {
                            version = os_version;
                        }
                    }
                    return "Connected (v%s)".printf(version);

                case Models.ServerStatus.CONNECTING:
                    return "Connecting...";

                case Models.ServerStatus.OFFLINE:
                    return "Disconnected";

                case Models.ServerStatus.ERROR:
                    return "Connection Error";

                default:
                    return server.get_status_text();
            }
        }
    }
}
