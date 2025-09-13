using Gtk;
using Gee;

namespace SysMedicUI {
    public class MainWindow : Gtk.ApplicationWindow {
        private Application app;
        private Services.ServerManager server_manager;
        private Services.ApiClient api_client;
        private Services.WebSocketManager? websocket_manager = null;

        // Main layout widgets
        private Gtk.Paned main_paned;
        private Widgets.ServerSidebar server_sidebar;
        private Widgets.MetricsPanel metrics_panel;
        private Widgets.UserPanel user_panel;
        private SysMedicUI.Widgets.DisconnectScreen? disconnect_screen = null;
        private Gtk.Stack main_stack;
        private Gtk.Stack content_stack;
        private Gtk.HeaderBar header_bar;

        // Debug console window
        private Gtk.Window debug_window;
        private Gtk.TextView debug_console;
        private Gtk.ScrolledWindow debug_scroll;
        private bool auto_scroll = true;




        // Header bar status
        private Gtk.Image header_status_icon;
        private Gtk.Label header_status_label;

        // Menu items and buttons that need to be controlled
        private Gtk.Button refresh_button;
        private Gtk.Button sidebar_toggle_button;
        private Gtk.Box compact_server_info;
        private Gtk.Label compact_server_label;
        private Gtk.Label compact_status_label;
        private bool sidebar_visible = true;

        // Current state
        private Models.Server? current_server = null;
        private bool current_server_connected = false;
        private uint refresh_timeout_id = 0;

        // Display update throttling
        private bool needs_display_update = false;
        private uint display_update_timeout = 0;

        // UI state tracking to prevent animations during rapid state changes
        private string current_ui_state = "";
        private uint ui_state_stability_timeout = 0;
        private const uint UI_STATE_STABILITY_DELAY = 300; // 300ms delay before UI changes
        private bool is_transitioning = false; // Track ongoing transitions
        private uint server_selection_timeout = 0; // Debounce server selection
        private const uint SERVER_SELECTION_DELAY = 150; // 150ms delay for server selection

        public MainWindow(Application app, Services.ServerManager server_manager, Services.WebSocketManager? websocket_manager = null) {
            Object(application: app);
            this.app = app;
            this.server_manager = server_manager;

            setup_window();
            setup_header_bar();
            setup_layout();
            connect_signals();
            setup_auto_refresh();

            // Set WebSocket manager and connect signals if provided
            if (websocket_manager != null) {
                set_websocket_manager(websocket_manager);
            }

            // Initial update of menu items
            update_connection_menu_items();
        }

        private void setup_window() {
            set_title("SysMedic UI");
            set_default_size(1200, 800);
            set_position(Gtk.WindowPosition.CENTER);

            // Set window icon
            try {
                set_icon_name("system-monitor");
            } catch (Error e) {
                // Fallback to default icon
                debug("Could not set window icon: %s", e.message);
            }
        }

        private void setup_header_bar() {
            header_bar = new Gtk.HeaderBar();
            header_bar.set_show_close_button(true);
            header_bar.set_title("SysMedic UI");
            header_bar.set_has_subtitle(true);

            // Add refresh button
            refresh_button = new Gtk.Button.from_icon_name("view-refresh-symbolic", Gtk.IconSize.BUTTON);
            refresh_button.set_tooltip_text("Refresh current server (F5)");
            refresh_button.clicked.connect(() => {
                refresh_current_server();
            });
            header_bar.pack_end(refresh_button);

            // Sidebar toggle button
            sidebar_toggle_button = new Gtk.Button.from_icon_name("open-menu-symbolic", Gtk.IconSize.BUTTON);
            sidebar_toggle_button.set_name("sidebar-toggle");
            sidebar_toggle_button.set_tooltip_text("Toggle sidebar (Ctrl+B)");
            sidebar_toggle_button.clicked.connect(() => {
                toggle_sidebar();
            });
            header_bar.pack_start(sidebar_toggle_button);

            // Debug control dropdown menu
            var debug_button = new Gtk.MenuButton();
            debug_button.set_image(new Gtk.Image.from_icon_name("preferences-system-symbolic", Gtk.IconSize.BUTTON));
            debug_button.set_tooltip_text("Debug controls");

            var debug_menu = new Gtk.Menu();



            var debug_console_item = new Gtk.MenuItem.with_label("Debug Console");
            debug_console_item.activate.connect(() => {
                show_debug_console_window();
            });
            debug_menu.append(debug_console_item);

            debug_menu.append(new Gtk.SeparatorMenuItem());

            var auto_connect_item = new Gtk.MenuItem.with_label("Enable Auto-Connect");
            auto_connect_item.activate.connect(() => {
                enable_auto_connect();
            });
            debug_menu.append(auto_connect_item);

            var disable_auto_connect_item = new Gtk.MenuItem.with_label("Disable Auto-Connect");
            disable_auto_connect_item.activate.connect(() => {
                disable_auto_connect();
            });
            debug_menu.append(disable_auto_connect_item);

            // Set initial state of menu items
            update_connection_menu_items();

            debug_menu.show_all();
            debug_button.set_popup(debug_menu);
            header_bar.pack_end(debug_button);



            // Connection status indicator
            var status_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
            header_status_icon = new Gtk.Image.from_icon_name("network-wireless-signal-excellent-symbolic", Gtk.IconSize.BUTTON);
            header_status_label = new Gtk.Label("No server selected");
            header_status_label.get_style_context().add_class("dim-label");
            status_box.pack_start(header_status_icon, false, false, 0);
            status_box.pack_start(header_status_label, false, false, 0);
            header_bar.pack_start(status_box);

            set_titlebar(header_bar);

            // Update header when server changes
            server_manager.current_server_changed.connect((server) => {
                if (server != null) {
                    header_bar.set_subtitle(server.get_display_name());
                } else {
                    header_bar.set_subtitle("No server selected");
                }
                // Update connection status for header bar
                update_connection_status();
                // Update menu items based on current server
                update_connection_menu_items();
            });
        }

        private void setup_layout() {
            // Main paned container
            main_paned = new Gtk.Paned(Gtk.Orientation.HORIZONTAL);
            // Set position after window is realized to be responsive

            // Create sidebar
            server_sidebar = new Widgets.ServerSidebar(server_manager);
            server_sidebar.set_size_request(280, -1);
            main_paned.pack1(server_sidebar, false, false);

            // Create compact server info (initially hidden)
            setup_compact_server_info();

            // Create main content stack
            main_stack = new Gtk.Stack();
            main_stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE);
            main_stack.set_transition_duration(150);

            // Create welcome screen
            var welcome_box = create_welcome_screen();
            main_stack.add_named(welcome_box, "welcome");

            // Create content stack for right side (server details or disconnect screen)
            content_stack = new Gtk.Stack();
            content_stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE);
            content_stack.set_transition_duration(150);

            // Create server content box with content paned
            var server_content_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);

            // Create main content paned (metrics and users)
            var content_paned = new Gtk.Paned(Gtk.Orientation.VERTICAL);
            content_paned.set_position(400);

            // Create metrics panel
            metrics_panel = new Widgets.MetricsPanel();
            content_paned.pack1(metrics_panel, true, false);

            // Create user panel
            user_panel = new Widgets.UserPanel();
            content_paned.pack2(user_panel, true, true);

            // Add content paned to server content box
            server_content_box.pack_start(content_paned, true, true, 0);

            // Add server content to content stack
            content_stack.add_named(server_content_box, "server-details");

            main_stack.add_named(content_stack, "content");
            main_paned.pack2(main_stack, true, true);

            add(main_paned);

            // Show welcome screen initially
            main_stack.set_visible_child_name("welcome");

            // Make sure everything is visible
            show_all();

            // Set paned position after widgets are shown
            GLib.Timeout.add(50, () => {
                main_paned.set_position(300);
                return false;
            });
        }

        private Gtk.Widget create_welcome_screen() {
            var welcome_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 20);
            welcome_box.set_halign(Gtk.Align.CENTER);
            welcome_box.set_valign(Gtk.Align.CENTER);
            welcome_box.set_margin_top(50);
            welcome_box.set_margin_bottom(50);
            welcome_box.set_margin_start(50);
            welcome_box.set_margin_end(50);

            // Welcome icon - use a simple fallback if system-monitor isn't available
            var icon = new Gtk.Image();
            try {
                icon = new Gtk.Image.from_icon_name("system-monitor", Gtk.IconSize.DIALOG);
                icon.set_pixel_size(64);
            } catch {
                // Fallback to a simple text if icon fails
                icon = new Gtk.Image.from_icon_name("application-x-executable", Gtk.IconSize.DIALOG);
                icon.set_pixel_size(64);
            }
            welcome_box.pack_start(icon, false, false, 0);

            // Welcome title - make it bigger and more visible
            var title = new Gtk.Label("Welcome to SysMedic UI");
            title.set_markup("<span size='x-large' weight='bold'>Welcome to SysMedic UI</span>");
            title.set_halign(Gtk.Align.CENTER);
            welcome_box.pack_start(title, false, false, 0);

            // Welcome description - simpler and clearer
            var description = new Gtk.Label("Monitor your Linux servers from a single interface.\n\nClick 'Add Server' below to get started.");
            description.set_justify(Gtk.Justification.CENTER);
            description.set_halign(Gtk.Align.CENTER);
            description.set_line_wrap(true);
            welcome_box.pack_start(description, false, false, 0);

            // Add server button - make it more prominent
            var add_button = new Gtk.Button.with_label("Add Server");
            add_button.set_size_request(150, 40);
            add_button.set_halign(Gtk.Align.CENTER);
            add_button.clicked.connect(() => {
                show_add_server_dialog();
            });
            welcome_box.pack_start(add_button, false, false, 15);

            welcome_box.show_all();
            return welcome_box;
        }

        private void connect_signals() {
            // Server selection changed
            server_sidebar.server_selected.connect((server) => {
                select_server(server);
            });

            // Server refresh requested from sidebar
            server_sidebar.server_refresh_requested.connect((server) => {
                // Only allow refresh when auto-connect is enabled
                if (websocket_manager != null && !websocket_manager.get_auto_connect()) {
                    add_debug_message("INFO", "Sidebar refresh blocked: Auto-connect is disabled");
                    return;
                }
                refresh_server_data(server);
            });

            // Server connect requested from sidebar
            server_sidebar.server_connect_requested.connect((server) => {
                if (websocket_manager != null) {
                    add_debug_message("INFO", @"Connect requested for $(server.name)");
                    websocket_manager.reconnect_server(server);
                }
            });

            // Server disconnect requested from sidebar
            server_sidebar.server_disconnect_requested.connect((server) => {
                if (websocket_manager != null) {
                    add_debug_message("INFO", @"Disconnect requested for $(server.name)");
                    websocket_manager.disconnect_from_server(server);
                }
            });

            // Server manager signals
            server_manager.server_added.connect((server) => {
                // If this is the first server, select it
                if (server_manager.get_server_count() == 1) {
                    select_server(server);
                }
            });

            server_manager.server_updated.connect((server) => {
                if (current_server == server) {
                    update_display();
                    update_connection_status();
                }
            });

            server_manager.current_server_changed.connect((server) => {
                debug("=== CURRENT SERVER CHANGED SIGNAL ===");
                debug("Previous current_server: %s", current_server != null ? current_server.name : "null");
                debug("New current_server: %s", server != null ? server.name : "null");
                if (server != null) {
                    debug("New server ID: %s", server.id);
                    debug("New server status: %s", server.status.to_string());
                }

                current_server = server;
                if (server != null) {
                    current_server_connected = (server.status == Models.ServerStatus.ONLINE);
                    debug("Set current_server_connected to: %s", current_server_connected.to_string());
                } else {
                    current_server_connected = false;
                }
                debug("Calling update_display() from current_server_changed");
                update_display();
                update_connection_status();
            });

            // Window close handler
            delete_event.connect(() => {
                cleanup();
                return false;
            });
        }

        private void select_server(Models.Server server) {
            debug("=== SELECT SERVER CALLED ===");
            debug("Selected server: %s (ID: %s)", server.name, server.id);
            debug("Server status: %s", server.status.to_string());

            // Prevent rapid server switching by debouncing selection
            if (server_selection_timeout != 0) {
                Source.remove(server_selection_timeout);
                server_selection_timeout = 0;
            }

            // If already transitioning, defer the selection
            if (is_transitioning) {
                debug("Deferring server selection due to ongoing transition");
                server_selection_timeout = Timeout.add(SERVER_SELECTION_DELAY, () => {
                    perform_server_selection(server);
                    server_selection_timeout = 0;
                    return false;
                });
                return;
            }

            // For immediate selection when not transitioning
            perform_server_selection(server);
        }

        private void perform_server_selection(Models.Server server) {
            debug("=== PERFORMING SERVER SELECTION ===");
            debug("Server: %s (ID: %s)", server.name, server.id);

            // Clear cached data from previous server to prevent data pollution
            clear_cached_server_data(server);

            // Check for cached data that might be problematic
            debug("Server current_metrics exists: %s", (server.current_metrics != null).to_string());
            debug("Server current_users exists: %s", (server.current_users != null).to_string());

            if (server.current_metrics != null) {
                debug("Cached metrics hostname: %s", server.current_metrics.hostname ?? "null");
                debug("Should match server hostname: %s", server.hostname);
                if (server.current_metrics.hostname != server.hostname) {
                    debug("*** WARNING: Cached metrics hostname mismatch! ***");
                }
            }

            if (websocket_manager != null) {
                bool is_connected = websocket_manager.is_server_connected(server);
                debug("WebSocket connected: %s", is_connected.to_string());
            }

            current_ui_state = ""; // Reset UI state when switching servers
            debug("Calling server_manager.set_current_server()");
            server_manager.set_current_server(server);
            server_sidebar.select_server(server);

            // Update compact server info if sidebar is hidden
            if (!sidebar_visible) {
                update_compact_server_info();
            }

            // Check server connection status and show appropriate view
            debug("Calling update_main_view_for_server()");
            update_main_view_for_server(server);

            // If WebSocket is connected, request fresh data immediately
            if (websocket_manager != null && websocket_manager.is_server_connected(server)) {
                debug("Requesting fresh data for newly selected connected server: %s", server.name);
                websocket_manager.request_system_info_from_server(server);
                websocket_manager.request_user_activity_from_server(server);
            }

            debug("Server selection complete for: %s", server.name);
        }

        private void clear_cached_server_data(Models.Server server) {
            debug("=== CLEARING CACHED SERVER DATA ===");
            debug("Clearing cached data for server: %s", server.name);

            // Check if server is actually disconnected before clearing data
            bool is_disconnected = true;
            if (websocket_manager != null) {
                is_disconnected = !websocket_manager.is_server_connected(server);
            } else {
                is_disconnected = server.status != Models.ServerStatus.ONLINE;
            }

            if (is_disconnected) {
                // Clear cached metrics and user data for disconnected servers to prevent showing stale data
                if (server.current_metrics != null) {
                    debug("-> Clearing cached metrics for disconnected server %s", server.name);
                    server.current_metrics = null;
                }
                if (server.current_users != null) {
                    debug("-> Clearing cached users for disconnected server %s", server.name);
                    server.current_users = null;
                }
            } else {
                debug("-> Server %s is connected, keeping cached data", server.name);
            }
        }

        private void update_display() {
            if (current_server == null) {
                debug("No current server, showing welcome screen");
                main_stack.set_visible_child_name("welcome");
                return;
            }

            debug("=== UPDATE DISPLAY CALLED ===");
            debug("Current server: %s (ID: %s)", current_server.name, current_server.id);
            debug("Current server status: %s", current_server.status.to_string());
            debug("Current UI state: %s", current_ui_state);

            // Check what UI state should be shown
            string target_ui_state = determine_target_ui_state(current_server);

            // If state hasn't changed, don't trigger any updates
            if (target_ui_state == current_ui_state) {
                debug("UI state unchanged (%s), skipping update", current_ui_state);
                return;
            }

            debug("=== UI STATE CHANGE DETECTED ===");
            debug("Previous state: %s", current_ui_state);
            debug("Target state: %s", target_ui_state);
            debug("For server: %s", current_server.name);

            // If we're currently transitioning, wait for it to complete
            if (is_transitioning) {
                debug("Transition in progress, deferring UI state change");
                Timeout.add(50, () => {
                    if (!is_transitioning) {
                        update_display();
                    }
                    return false;
                });
                return;
            }

            // Cancel any pending state change
            if (ui_state_stability_timeout != 0) {
                Source.remove(ui_state_stability_timeout);
                ui_state_stability_timeout = 0;
            }

            // For rapid state changes, apply immediately if moving to the same state
            if (target_ui_state == current_ui_state) {
                debug("UI state unchanged (%s), skipping update", current_ui_state);
                return;
            }

            // Add stability delay to prevent rapid switching for all state changes
            ui_state_stability_timeout = Timeout.add(UI_STATE_STABILITY_DELAY, () => {
                if (current_server != null && !is_transitioning) {
                    // Re-check the state to make sure it's still the same
                    string final_state = determine_target_ui_state(current_server);
                    if (final_state == target_ui_state) {
                        debug("Applying stable UI state: %s", final_state);
                        is_transitioning = true;
                        apply_ui_state_change(current_server, final_state);
                        current_ui_state = final_state;

                        // Reset transition flag after animation completes
                        Timeout.add(200, () => {
                            is_transitioning = false;
                            return false;
                        });
                    } else {
                        debug("State changed during stability delay: %s -> %s, scheduling new update",
                              target_ui_state, final_state);
                        // Trigger another update with the new state
                        Idle.add(() => {
                            if (!is_transitioning) {
                                update_display();
                            }
                            return false;
                        });
                    }
                }
                ui_state_stability_timeout = 0;
                return false;
            });
        }

        private string determine_target_ui_state(Models.Server server) {
            debug("=== DETERMINING UI STATE FOR SERVER ===");
            debug("Server: %s (ID: %s)", server.name, server.id);
            debug("Server status: %s", server.status.to_string());

            if (websocket_manager != null) {
                bool ws_connected = websocket_manager.is_server_connected(server);
                var client = websocket_manager.get_client(server);
                var ws_state = client != null ? client.get_state() : Services.WebSocketState.DISCONNECTED;

                debug("WebSocket connected: %s", ws_connected.to_string());
                debug("WebSocket state: %s", ws_state.to_string());
                debug("Client exists: %s", (client != null).to_string());

                if (ws_connected) {
                    debug("-> Returning 'connected' for %s", server.name);
                    return "connected";
                } else {
                    debug("-> Returning 'disconnected' for %s", server.name);
                    return "disconnected";
                }
            } else {
                debug("WebSocket manager is null, using server status");
                // Fallback to server status
                if (server.status == Models.ServerStatus.ONLINE) {
                    debug("-> Returning 'connected' for %s (server status ONLINE)", server.name);
                    return "connected";
                } else {
                    debug("-> Returning 'disconnected' for %s (server status %s)", server.name, server.status.to_string());
                    return "disconnected";
                }
            }
        }

        private void apply_ui_state_change(Models.Server server, string ui_state) {
            debug("=== APPLYING UI STATE CHANGE ===");
            debug("Server: %s (ID: %s)", server.name, server.id);
            debug("UI State: %s", ui_state);
            debug("Current server: %s", current_server != null ? current_server.name : "null");

            switch (ui_state) {
                case "connected":
                    debug("-> Showing server details for %s", server.name);
                    show_server_details();
                    if (metrics_panel != null) {
                        if (server.current_metrics == null) {
                            metrics_panel.show_loading();
                        } else {
                            metrics_panel.update_metrics(server.current_metrics);
                        }
                    }
                    break;

                case "disconnected":
                    debug("-> Showing disconnect screen for %s", server.name);
                    show_content_disconnect_screen(server);
                    break;

                default:
                    debug("Unknown UI state: %s", ui_state);
                    show_content_disconnect_screen(server);
                    break;
            }

            // Update side panels and UI elements
            update_side_panels_and_ui(server);
        }

        private void update_side_panels_and_ui(Models.Server server) {
            debug("=== UPDATING SIDE PANELS FOR SERVER ===");
            debug("Server: %s (ID: %s)", server.name, server.id);
            debug("Server has current_metrics: %s", (server.current_metrics != null).to_string());
            debug("Server has current_users: %s", (server.current_users != null).to_string());

            if (server.current_metrics != null) {
                debug("Metrics timestamp: %s", server.current_metrics.timestamp.to_string());
                debug("Metrics server name: %s", server.current_metrics.hostname ?? "null");
            }

            // Update metrics and user panels based on connection state
            update_side_panels_for_server(server);

            // Update user panel visibility based on connection status
            update_user_panel_visibility();
        }

        private void refresh_server_data(Models.Server server) {
            debug("Refresh requested for server: %s", server.name);

            // If WebSocket is connected, request fresh data
            if (websocket_manager != null && websocket_manager.is_server_connected(server)) {
                websocket_manager.request_system_info_from_server(server);
                websocket_manager.request_user_activity_from_server(server);
                websocket_manager.request_processes_from_server(server);
                websocket_manager.request_network_info_from_server(server);
                websocket_manager.request_disk_info_from_server(server);
                websocket_manager.request_services_from_server(server);
                websocket_manager.request_logs_from_server(server);
                return;
            }

            // If not connected via WebSocket, check if we should try to establish connection
            if (websocket_manager != null) {
                // Don't auto-connect to manually disconnected servers
                if (websocket_manager.is_manually_disconnected(server)) {
                    debug("Refresh blocked: Server %s is manually disconnected", server.name);
                    return;
                }

                // Check if already connecting to avoid duplicate connection attempts
                var existing_client = websocket_manager.get_client(server);
                if (existing_client == null || existing_client.get_state() != Services.WebSocketState.CONNECTING) {
                    // Try to reconnect via WebSocket only if auto-connect is enabled
                    if (websocket_manager.get_auto_connect()) {
                        connect_to_server_websocket(server);
                    } else {
                        debug("Refresh blocked: Auto-connect is disabled for server %s", server.name);
                    }
                } else {
                    debug("Server %s already connecting, skipping reconnect attempt", server.name);
                }
            }
        }

        public void refresh_current_server() {
            // Only allow refresh when auto-connect is enabled
            if (websocket_manager != null && !websocket_manager.get_auto_connect()) {
                add_debug_message("INFO", "Refresh blocked: Auto-connect is disabled");
                return;
            }

            // Block refresh for manually disconnected servers
            if (current_server != null && websocket_manager != null && websocket_manager.is_manually_disconnected(current_server)) {
                add_debug_message("INFO", @"Refresh blocked: Server $(current_server.name) is manually disconnected");
                return;
            }

            if (current_server != null) {
                refresh_server_data(current_server);
            }
        }

        public void enable_auto_connect() {
            if (websocket_manager != null) {
                var current_state = websocket_manager.get_auto_connect();
                add_debug_message("INFO", @"Enabling auto-connect (was: $(current_state ? "enabled" : "disabled"))");

                if (current_state) {
                    add_debug_message("INFO", "Auto-connect already enabled - no action needed");
                    return;
                }

                websocket_manager.set_auto_connect(true);
                add_debug_message("INFO", "Auto-connect enabled - connecting to offline servers");
            }
            update_connection_menu_items();
        }

        public void disable_auto_connect() {
            if (websocket_manager != null) {
                var current_state = websocket_manager.get_auto_connect();
                add_debug_message("INFO", @"Disabling auto-connect (was: $(current_state ? "enabled" : "disabled"))");

                if (!current_state) {
                    add_debug_message("INFO", "Auto-connect already disabled - no action needed");
                    return;
                }

                websocket_manager.set_auto_connect(false);
                add_debug_message("INFO", "Auto-connect disabled - disconnecting all servers");
            }
            update_connection_menu_items();
        }

        private void update_connection_menu_items() {
            if (websocket_manager != null && refresh_button != null) {
                bool auto_connect_enabled = websocket_manager.get_auto_connect();
                bool has_current_server = current_server != null;
                bool current_server_connected = has_current_server && websocket_manager.is_server_connected(current_server);
                bool current_server_manually_disconnected = has_current_server && websocket_manager.is_manually_disconnected(current_server);

                bool refresh_should_be_enabled = auto_connect_enabled && has_current_server && current_server_connected && !current_server_manually_disconnected;
                refresh_button.set_sensitive(refresh_should_be_enabled);

                debug("Refresh button sensitivity: enabled=%s (auto_connect=%s, has_server=%s, connected=%s, manually_disconnected=%s)",
                      refresh_should_be_enabled.to_string(), auto_connect_enabled.to_string(),
                      has_current_server.to_string(), current_server_connected.to_string(), current_server_manually_disconnected.to_string());

                if (!auto_connect_enabled) {
                    refresh_button.set_tooltip_text("Refresh current server (Auto-Connect Disabled)");
                } else if (!has_current_server) {
                    refresh_button.set_tooltip_text("Refresh current server (No Server Selected)");
                } else if (current_server_manually_disconnected) {
                    refresh_button.set_tooltip_text("Refresh current server (Manually Disconnected)");
                } else if (current_server_connected) {
                    refresh_button.set_tooltip_text("Refresh current server (F5)");
                } else {
                    refresh_button.set_tooltip_text("Refresh current server (F5)");
                }

                debug("Menu items updated: auto_connect=%s, has_server=%s, connected=%s, manually_disconnected=%s",
                      auto_connect_enabled.to_string(), has_current_server.to_string(), current_server_connected.to_string(), current_server_manually_disconnected.to_string());
            }
        }

        private void connect_to_server_websocket(Models.Server server) {
            if (websocket_manager == null) {
                warning("WebSocket manager not available");
                return;
            }

            debug("Connecting to server via WebSocket: %s", server.name);

            // Show loading indicators when actually connecting
            // Only show loading if we're currently displaying server details
            if (metrics_panel != null && content_stack != null && content_stack.get_visible_child_name() == "server-details") {
                metrics_panel.show_loading();
            }
            if (user_panel != null && content_stack != null && content_stack.get_visible_child_name() == "server-details") {
                user_panel.show_loading();
            }

            // Show connecting status immediately
            server.update_status(Models.ServerStatus.CONNECTING);
            update_connection_status();

            // Connect to server via WebSocket
            websocket_manager.connect_to_server.begin(server, (obj, res) => {
                try {
                    bool success = websocket_manager.connect_to_server.end(res);
                    if (success) {
                        debug("WebSocket connection successful for: %s", server.name);
                        // Connection established, data will come via signals
                    } else {
                        debug("WebSocket connection failed for: %s", server.name);
                        server.update_status(Models.ServerStatus.ERROR, "Failed to connect");
                        // Hide loading indicators
                        if (server == current_server) {
                            // Only show loading if we're currently displaying server details
                            if (metrics_panel != null && content_stack != null && content_stack.get_visible_child_name() == "server-details") {
                                metrics_panel.show_loading();
                            }
                            if (user_panel != null && content_stack != null && content_stack.get_visible_child_name() == "server-details") {
                                user_panel.show_loading();
                            }
                        }
                    }
                } catch (Error e) {
                    warning("WebSocket connection error for %s: %s", server.name, e.message);
                    server.update_status(Models.ServerStatus.ERROR, e.message);
                }
            });
        }

        public void show_add_server_dialog() {
            var dialog = new Widgets.AddServerDialog(this);
            dialog.server_added.connect((server) => {
                server_manager.add_server(server);
                select_server(server);
            });
            dialog.show();
        }

        public void show_add_server_dialog_with_url(string url) {
            var dialog = new Widgets.AddServerDialog(this);
            dialog.set_from_url(url);
            dialog.server_added.connect((server) => {
                // Check if server already exists
                var existing_servers = server_manager.get_servers();
                bool server_exists = false;

                foreach (var existing_server in existing_servers) {
                    if (existing_server.hostname == server.hostname &&
                        existing_server.port == server.port) {
                        // Server already exists, just select it
                        select_server(existing_server);
                        server_exists = true;
                        break;
                    }
                }

                if (!server_exists) {
                    // Add new server
                    server_manager.add_server(server);
                    select_server(server);
                }
            });
            dialog.show();
        }

        public void remove_current_server() {
            if (current_server != null) {
                var dialog = new Gtk.MessageDialog(
                    this,
                    Gtk.DialogFlags.MODAL,
                    Gtk.MessageType.QUESTION,
                    Gtk.ButtonsType.YES_NO,
                    "Remove server '%s'?", current_server.name
                );

                dialog.secondary_text = "This will permanently remove the server from your list. This action cannot be undone.";
                dialog.response.connect((response_id) => {
                    if (response_id == Gtk.ResponseType.YES) {
                        server_manager.remove_server(current_server);
                    }
                    dialog.destroy();
                });

                dialog.show();
            }
        }

        private void setup_auto_refresh() {
            // Auto-refresh every 30 seconds
            refresh_timeout_id = Timeout.add_seconds(30, () => {
                if (current_server != null && current_server.is_connected()) {
                    debug("Auto-refresh triggered for server: %s (status: %s)", current_server.name, current_server.get_status_text());
                    refresh_server_data(current_server);
                } else if (current_server != null) {
                    debug("Auto-refresh skipped for server: %s (status: %s)", current_server.name, current_server.get_status_text());
                }
                return true; // Continue the timeout
            });
        }

        private void cleanup() {
            // Remove auto-refresh timeout
            if (refresh_timeout_id > 0) {
                Source.remove(refresh_timeout_id);
                refresh_timeout_id = 0;
            }

            // Cancel any pending API requests
            api_client.cancel_all_requests();
        }

        // Keyboard shortcuts
        public override bool key_press_event(Gdk.EventKey event) {
            // Handle F5 for refresh (only if auto-connect is enabled)
            if (event.keyval == Gdk.Key.F5) {
                if (websocket_manager != null && websocket_manager.get_auto_connect()) {
                    if (current_server != null && websocket_manager.is_manually_disconnected(current_server)) {
                        add_debug_message("INFO", @"F5 refresh blocked: Server $(current_server.name) is manually disconnected");
                    } else {
                        refresh_current_server();
                    }
                } else {
                    add_debug_message("INFO", "F5 refresh blocked: Auto-connect is disabled");
                }
                return true;
            }

            // Handle Ctrl+B for sidebar toggle
            if ((event.state & Gdk.ModifierType.CONTROL_MASK) != 0 && event.keyval == Gdk.Key.b) {
                toggle_sidebar();
                return true;
            }

            // Handle Delete key for removing current server
            if (event.keyval == Gdk.Key.Delete && current_server != null) {
                remove_current_server();
                return true;
            }

            // Handle Ctrl+D for removing current server
            if ((event.state & Gdk.ModifierType.CONTROL_MASK) != 0 &&
                event.keyval == Gdk.Key.d && current_server != null) {
                remove_current_server();
                return true;
            }

            return base.key_press_event(event);
        }

        private void setup_compact_server_info() {
            compact_server_info = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
            compact_server_info.get_style_context().add_class("compact-server-info");
            compact_server_info.set_margin_start(8);
            compact_server_info.set_margin_end(8);
            compact_server_info.set_margin_top(4);
            compact_server_info.set_margin_bottom(4);
            compact_server_info.set_no_show_all(true);

            // Menu icon button
            var menu_icon = new Gtk.Button.from_icon_name("view-sidebar-symbolic", Gtk.IconSize.LARGE_TOOLBAR);
            menu_icon.get_style_context().add_class("flat");
            menu_icon.set_tooltip_text("Show sidebar");
            menu_icon.clicked.connect(() => {
                toggle_sidebar();
            });
            compact_server_info.pack_start(menu_icon, false, false, 0);

            // Server info box
            var server_info_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 2);

            compact_server_label = new Gtk.Label("");
            compact_server_label.set_halign(Gtk.Align.START);
            compact_server_label.get_style_context().add_class("compact-server-name");
            server_info_box.pack_start(compact_server_label, false, false, 0);

            compact_status_label = new Gtk.Label("");
            compact_status_label.set_halign(Gtk.Align.START);
            compact_status_label.get_style_context().add_class("dim-label");
            server_info_box.pack_start(compact_status_label, false, false, 0);

            compact_server_info.pack_start(server_info_box, true, true, 0);

            // Add to metrics panel (will be inserted at top when sidebar is hidden)
        }

        private void toggle_sidebar() {
            sidebar_visible = !sidebar_visible;

            if (sidebar_visible) {
                // Show sidebar
                server_sidebar.show();
                main_paned.set_position(300);
                sidebar_toggle_button.set_image(new Gtk.Image.from_icon_name("go-previous-symbolic", Gtk.IconSize.BUTTON));
                sidebar_toggle_button.set_tooltip_text("Hide sidebar (Ctrl+B)");

                // Remove compact info from metrics panel
                if (compact_server_info.get_parent() != null) {
                    ((Gtk.Container)compact_server_info.get_parent()).remove(compact_server_info);
                }
                compact_server_info.hide();
            } else {
                // Hide sidebar
                server_sidebar.hide();
                main_paned.set_position(0);
                sidebar_toggle_button.set_image(new Gtk.Image.from_icon_name("open-menu-symbolic", Gtk.IconSize.BUTTON));
                sidebar_toggle_button.set_tooltip_text("Show sidebar (Ctrl+B)");

                // Add compact info to metrics panel
                if (metrics_panel != null && compact_server_info.get_parent() == null) {
                    metrics_panel.add_compact_info(compact_server_info);
                    update_compact_server_info();
                }
                compact_server_info.show_all();
            }

            add_debug_message("INFO", sidebar_visible ? "Sidebar shown" : "Sidebar hidden");
        }

        private void update_compact_server_info() {
            if (current_server == null) {
                compact_server_label.set_text("No server selected");
                compact_status_label.set_text("");
                return;
            }

            // Set server name and address
            compact_server_label.set_markup(@"<b>$(current_server.name)</b> - $(current_server.hostname):$(current_server.port)");

            // Set status and load info
            string status_text = "";
            if (current_server_connected) {
                if (current_server.current_metrics != null) {
                    status_text = @"$(current_server.current_metrics.get_status_display_text()) - Load: $(current_server.current_metrics.load_1min.to_string())";
                } else {
                    status_text = "Connected - Loading data...";
                }
            } else {
                switch (current_server.status) {
                    case Models.ServerStatus.OFFLINE:
                        status_text = "Disconnected";
                        break;
                    case Models.ServerStatus.ERROR:
                        status_text = "Error";
                        break;
                    case Models.ServerStatus.CONNECTING:
                        status_text = "Connecting...";
                        break;
                    default:
                        status_text = "Unknown";
                        break;
                }
            }
            compact_status_label.set_markup(@"<small>$(status_text)</small>");
        }

        public void set_websocket_manager(Services.WebSocketManager manager) {
            debug("Setting WebSocket manager and connecting signals");
            this.websocket_manager = manager;

            // Auto-select server if not already done and servers are available
            if (current_server == null) {
                var servers = server_manager.get_servers();
                if (servers.size > 0) {
                    select_server(servers[0]);
                }
            }

            // Connect WebSocket manager signals
            manager.server_data_updated.connect((server, metrics) => {
                debug("Signal received: server_data_updated for %s", server.name ?? "unknown");
                debug("Current server: %s", current_server?.name ?? "null");
                debug("Server comparison: %s", (server == current_server) ? "MATCH" : "NO MATCH");

                // Always update sidebar for any server that receives data
                if (server_sidebar != null) {
                    server_sidebar.update_server_item(server);
                }

                if (server == current_server) {
                    debug("Updating UI for matching server: %s", server.name ?? "unknown");
                    // Update metrics and stop loading
                    update_metrics_display(metrics);
                    update_connection_status();

                    // Hide loading indicators since we have data
                    if (metrics_panel != null) {
                        // The update_metrics call above should handle hiding loading
                    }

                    // Log to debug console
                    string server_name = server.name ?? "unknown";
                    string cpu_str = metrics.cpu_percent.to_string();
                    string memory_str = metrics.memory_percent.to_string();
                    add_debug_message("WS", @"System metrics received from $(server_name): CPU=$(cpu_str)%, Memory=$(memory_str)%");
                } else {
                    debug("Ignoring data for non-current server: %s", server.name ?? "unknown");
                }
            });

            manager.server_users_updated.connect((server, users) => {
                if (server == current_server) {
                    debug("Updating user panel with %d users", users.size);
                    if (user_panel != null) {
                        user_panel.update_users(users);
                    }

                    // Log to debug console
                    string server_name = server.name ?? "unknown";
                    add_debug_message("WS", @"User activity received from $(server_name): $(users.size) users");
                }
            });

            manager.server_processes_updated.connect((server, processes) => {
                if (server == current_server) {
                    debug("Received process update with %u processes", processes.get_length());
                    // TODO: Update process panel when implemented

                    // Log to debug console
                    string server_name = server.name ?? "unknown";
                    add_debug_message("WS", @"Process data received from $(server_name): $(processes.get_length()) processes");
                }
            });

            manager.server_network_updated.connect((server, network_data) => {
                if (server == current_server) {
                    debug("Received network update");
                    // TODO: Update network panel when implemented

                    // Log to debug console
                    string server_name = server.name ?? "unknown";
                    add_debug_message("WS", @"Network data received from $(server_name)");
                }
            });

            manager.server_disk_updated.connect((server, disk_data) => {
                if (server == current_server) {
                    debug("Received disk update");
                    // TODO: Update disk panel when implemented

                    // Log to debug console
                    string server_name = server.name ?? "unknown";
                    add_debug_message("WS", @"Disk data received from $(server_name)");
                }
            });

            manager.server_services_updated.connect((server, services) => {
                if (server == current_server) {
                    debug("Received services update with %u services", services.get_length());
                    // TODO: Update services panel when implemented

                    // Log to debug console
                    string server_name = server.name ?? "unknown";
                    add_debug_message("WS", @"Services data received from $(server_name): $(services.get_length()) services");
                }
            });

            manager.server_logs_updated.connect((server, logs) => {
                if (server == current_server) {
                    debug("Received logs update with %u log entries", logs.get_length());
                    // TODO: Update logs panel when implemented

                    // Log to debug console
                    string server_name = server.name ?? "unknown";
                    add_debug_message("WS", @"Log data received from $(server_name): $(logs.get_length()) entries");
                }
            });

            manager.server_alert_received.connect((server, alert_data) => {
                show_alert_notification(server, alert_data);

                // Log to debug console
                string server_name = server.name ?? "unknown";
                add_debug_message("ALERT", @"Alert received from $(server_name)");
            });

            manager.server_connected.connect((server) => {
                debug("Server connected via WebSocket: %s", server.name);
                server.update_status(Models.ServerStatus.ONLINE);

                // Always update sidebar for any server connection change
                if (server_sidebar != null) {
                    server_sidebar.update_server_item(server);
                }

                // Log to debug console
                string server_name = server.name ?? "unknown";
                add_debug_message("CONN", @"WebSocket connected to $(server_name)");

                if (server == current_server) {
                    // Request initial data once connected
                    manager.request_system_info_from_server(server);
                    manager.request_user_activity_from_server(server);
                    manager.request_alerts_from_server(server);
                    manager.request_processes_from_server(server);
                    manager.request_network_info_from_server(server);
                    manager.request_disk_info_from_server(server);
                    manager.request_services_from_server(server);
                    manager.request_logs_from_server(server);

                    update_connection_status();
                    update_connection_menu_items();
                }
            });

            manager.server_disconnected.connect((server) => {
                debug("Server disconnected from WebSocket: %s", server.name);
                server.update_status(Models.ServerStatus.OFFLINE);

                // Always update sidebar for any server disconnection
                if (server_sidebar != null) {
                    server_sidebar.update_server_item(server);
                }

                // Log to debug console
                string server_name = server.name ?? "unknown";
                add_debug_message("CONN", @"WebSocket disconnected from $(server_name)");

                if (server == current_server) {
                    // Always show content disconnect screen to keep sidebar visible
                    show_content_disconnect_screen(server);
                    update_connection_status();
                    update_connection_menu_items();
                }
            });

            manager.connection_error.connect((server, error_message) => {
                debug("Connection error for server %s: %s", server.name, error_message);

                // Always update sidebar for any server error
                if (server_sidebar != null) {
                    server_sidebar.update_server_item(server);
                }

                // Log to debug console
                string server_name = server.name ?? "unknown";
                add_debug_message("ERROR", @"Connection error for $(server_name): $(error_message)");

                if (server == current_server) {
                    // Show disconnect screen in content area
                    show_content_disconnect_screen(server);
                    update_connection_status();
                }
            });

            manager.server_status_changed.connect((server) => {
                debug("Server status changed for %s: %s -> %s", server.name, server.get_status_text(), server.status.to_string());

                // Always update sidebar for any server status change
                if (server_sidebar != null) {
                    server_sidebar.update_server_item(server);
                }

                // Update connection status if it's the current server
                if (server == current_server) {
                    debug("Current server status changed to %s - updating display", server.status.to_string());
                    current_server_connected = (server.status == Models.ServerStatus.ONLINE);
                    update_connection_status();
                    update_connection_menu_items();

                    // Call update_display to handle the status change properly
                    update_display();
                    update_user_panel_visibility();

                    // Update compact server info if sidebar is hidden
                    if (!sidebar_visible) {
                        update_compact_server_info();
                    }
                }
            });
        }

        public void set_api_client(Services.ApiClient client) {
            this.api_client = client;
        }

        public void add_debug_message(string level, string message) {
            if (debug_console == null) return;

            var timestamp = new DateTime.now_local().format("%H:%M:%S");
            var buffer = debug_console.get_buffer();
            Gtk.TextIter end_iter;
            buffer.get_end_iter(out end_iter);

            var level_color = get_log_level_color(level);
            var formatted_message = @"[$timestamp] [$level] $message\n";

            buffer.insert_markup(ref end_iter, @"<span color='$level_color'>$formatted_message</span>", -1);

            if (auto_scroll && debug_window != null && debug_window.get_visible()) {
                // Scroll to bottom with margin to ensure we reach the actual bottom
                Idle.add(() => {
                    if (debug_scroll != null) {
                        var adjustment = debug_scroll.get_vadjustment();
                        adjustment.set_value(adjustment.get_upper() - adjustment.get_page_size());
                    }
                    return false;
                });
            }
        }

        private string get_log_level_color(string level) {
            switch (level.up()) {
                case "ERROR":
                    return "#e74c3c";
                case "WARN":
                case "WARNING":
                    return "#f39c12";
                case "ALERT":
                    return "#e67e22";
                case "CONN":
                    return "#3498db";
                case "WS":
                    return "#9b59b6";
                default:
                    return "#2c3e50";
            }
        }

        private void show_debug_console_window() {
            if (debug_window == null) {
                create_debug_console_window();
            }

            debug_window.present();
        }

        public void show_debug_window_on_startup() {
            debug("Debug window requested via command line argument");
            show_debug_console_window();
        }

        private void create_debug_console_window() {
            debug_window = new Gtk.Window();
            debug_window.set_title("Debug Console - SysMedic UI");
            debug_window.set_default_size(800, 600);
            debug_window.set_transient_for(this);
            debug_window.set_type_hint(Gdk.WindowTypeHint.DIALOG);
            debug_window.get_style_context().add_class("debug-window");

            var vbox = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);

            // Header bar for debug window
            var header = new Gtk.HeaderBar();
            header.set_show_close_button(true);
            header.set_title("Debug Console");

            var clear_button = new Gtk.Button.from_icon_name("edit-clear-all-symbolic", Gtk.IconSize.BUTTON);
            clear_button.set_tooltip_text("Clear console");
            clear_button.clicked.connect(() => {
                if (debug_console != null) {
                    var buffer = debug_console.get_buffer();
                    buffer.set_text("", 0);
                }
            });
            header.pack_start(clear_button);

            var scroll_toggle = new Gtk.ToggleButton();
            scroll_toggle.set_image(new Gtk.Image.from_icon_name("go-bottom-symbolic", Gtk.IconSize.BUTTON));
            scroll_toggle.set_tooltip_text("Auto-scroll to bottom");
            scroll_toggle.set_active(auto_scroll);
            scroll_toggle.toggled.connect(() => {
                auto_scroll = scroll_toggle.get_active();
            });
            header.pack_start(scroll_toggle);

            debug_window.set_titlebar(header);

            // Create scrolled window and text view
            debug_scroll = new Gtk.ScrolledWindow(null, null);
            debug_scroll.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC);
            debug_scroll.get_style_context().add_class("debug-scroll");

            debug_console = new Gtk.TextView();
            debug_console.set_editable(false);
            debug_console.set_cursor_visible(false);
            debug_console.set_wrap_mode(Gtk.WrapMode.WORD_CHAR);
            debug_console.get_style_context().add_class("debug-console");

            // Set monospace font
            var font_desc = Pango.FontDescription.from_string("Monospace 10");
            debug_console.override_font(font_desc);

            debug_scroll.add(debug_console);
            vbox.pack_start(debug_scroll, true, true, 0);

            debug_window.add(vbox);
            debug_window.show_all();

            // Setup debug logging to this console
            setup_debug_logging();
        }

        private void setup_debug_logging() {
            // Redirect GLib debug messages to our console
            GLib.Log.set_handler(null, GLib.LogLevelFlags.LEVEL_DEBUG, log_to_console);
            GLib.Log.set_handler(null, GLib.LogLevelFlags.LEVEL_INFO, log_to_console);
            GLib.Log.set_handler(null, GLib.LogLevelFlags.LEVEL_MESSAGE, log_to_console);
            GLib.Log.set_handler(null, GLib.LogLevelFlags.LEVEL_WARNING, log_to_console);
            GLib.Log.set_handler(null, GLib.LogLevelFlags.LEVEL_CRITICAL, log_to_console);
        }

        private void log_to_console(string? log_domain, GLib.LogLevelFlags log_level, string message) {
            if (debug_console == null) return;

            var timestamp = new DateTime.now_local().format("%H:%M:%S");
            string level_name = "DEBUG";
            string color = "#2c3e50";

            switch (log_level) {
                case GLib.LogLevelFlags.LEVEL_ERROR:
                    level_name = "ERROR";
                    color = "#e74c3c";
                    break;
                case GLib.LogLevelFlags.LEVEL_CRITICAL:
                    level_name = "CRITICAL";
                    color = "#c0392b";
                    break;
                case GLib.LogLevelFlags.LEVEL_WARNING:
                    level_name = "WARNING";
                    color = "#f39c12";
                    break;
                case GLib.LogLevelFlags.LEVEL_MESSAGE:
                    level_name = "MESSAGE";
                    color = "#3498db";
                    break;
                case GLib.LogLevelFlags.LEVEL_INFO:
                    level_name = "INFO";
                    color = "#27ae60";
                    break;
                case GLib.LogLevelFlags.LEVEL_DEBUG:
                    level_name = "DEBUG";
                    color = "#95a5a6";
                    break;
            }

            var buffer = debug_console.get_buffer();
            Gtk.TextIter end_iter;
            buffer.get_end_iter(out end_iter);

            var domain_text = log_domain != null ? @"[$log_domain] " : "";
            var formatted_message = @"[$timestamp] [$level_name] $domain_text$message\n";

            buffer.insert_markup(ref end_iter, @"<span color='$color'>$formatted_message</span>", -1);

            if (auto_scroll && debug_window != null && debug_window.get_visible()) {
                debug_console.scroll_to_iter(end_iter, 0.0, false, 0.0, 0.0);
            }
        }

        private void update_metrics_display(Models.SystemMetrics metrics) {
            if (metrics_panel != null) {
                metrics_panel.update_metrics(metrics);
            }
        }

        private void show_alert_notification(Models.Server server, Json.Object alert_data) {
            // Show notification for alerts
            var notification = new Notification("SysMedic Alert");

            string server_name = server.name ?? "unknown";
            if (alert_data.has_member("status")) {
                var status = alert_data.get_string_member("status");
                notification.set_body(@"Server $(server_name): $status");
            } else {
                notification.set_body(@"Alert received from server $(server_name)");
            }

            notification.set_icon(new ThemedIcon("dialog-warning"));
            app.send_notification("alert", notification);
        }

        private void update_main_view_for_server(Models.Server server) {
            // This method is deprecated in favor of the new stability-based approach
            // Redirect to the new update_display method
            debug("Redirecting update_main_view_for_server to update_display for %s", server.name);
            update_display();
        }

        private void update_side_panels_for_server(Models.Server server) {
            debug("=== UPDATE SIDE PANELS FOR SERVER ===");
            debug("Server: %s (ID: %s)", server.name, server.id);

            // Check if server is actually connected and working
            bool is_connected_and_working = false;

            if (websocket_manager != null) {
                bool ws_connected = websocket_manager.is_server_connected(server);
                var client = websocket_manager.get_client(server);
                var ws_state = client != null ? client.get_state() : Services.WebSocketState.DISCONNECTED;

                debug("WebSocket connected: %s, server status: %s", ws_connected.to_string(), server.status.to_string());

                // Only show normal panels if WebSocket is connected AND server status is ONLINE
                is_connected_and_working = ws_connected && server.status == Models.ServerStatus.ONLINE;
            } else {
                // Fallback: only consider working if server status is ONLINE
                is_connected_and_working = server.status == Models.ServerStatus.ONLINE;
            }

            debug("Server is_connected_and_working: %s", is_connected_and_working.to_string());

            if (is_connected_and_working) {
                // Server is connected and working - show normal metrics and user panels
                debug("-> Showing normal server data for connected server");
                if (server.current_metrics != null) {
                    // Validate that cached metrics actually belong to this server
                    if (server.current_metrics.hostname == server.hostname) {
                        debug("-> Updating metrics panel with validated server data");
                        metrics_panel.update_metrics(server.current_metrics);
                    } else {
                        debug("-> WARNING: Cached metrics hostname mismatch (%s vs %s), showing loading",
                              server.current_metrics.hostname ?? "null", server.hostname);
                        server.current_metrics = null; // Clear invalid cached data
                        // Only show loading if we're currently displaying server details
                        if (content_stack != null && content_stack.get_visible_child_name() == "server-details") {
                            metrics_panel.show_loading();
                        }
                    }
                } else {
                    debug("-> Showing loading for metrics panel");
                    // Only show loading if we're currently displaying server details
                    if (content_stack != null && content_stack.get_visible_child_name() == "server-details") {
                        metrics_panel.show_loading();
                    }
                }

                if (server.current_users != null) {
                    debug("-> Updating user panel with server data");
                    user_panel.update_users(server.current_users);
                } else {
                    debug("-> Showing loading for user panel");
                    // Only show loading if we're currently displaying server details
                    if (content_stack != null && content_stack.get_visible_child_name() == "server-details") {
                        user_panel.show_loading();
                    }
                }
            } else {
                // Server is not working (error, disconnected, connecting) - show error state
                debug("-> Showing error state for disconnected server");
                debug("-> Clearing any cached data and showing 'Server not connected' error");

                // Clear any cached data that might be from another server
                if (server.current_metrics != null) {
                    debug("-> WARNING: Disconnected server %s still has cached metrics data, clearing it", server.name);
                    server.current_metrics = null;
                }
                if (server.current_users != null) {
                    debug("-> WARNING: Disconnected server %s still has cached user data, clearing it", server.name);
                    server.current_users = null;
                }

                // Force panels to show error state and clear any displayed content
                debug("-> Forcing metrics and user panels to show error state");
                metrics_panel.show_error("Server not connected");
                user_panel.show_error("Server not connected");
            }
        }

        private void show_server_details() {
            main_stack.set_visible_child_name("content");
            content_stack.set_visible_child_name("server-details");
            update_user_panel_visibility();
        }



        private void show_content_disconnect_screen(Models.Server server) {
            debug("Showing content disconnect screen for server: %s (ID: %s)", server.name, server.id);
            debug("Current server: %s (ID: %s)", current_server != null ? current_server.name : "null", current_server != null ? current_server.id : "null");

            // Ensure we're only showing disconnect screen for the currently selected server
            if (current_server == null || server.id != current_server.id) {
                debug("WARNING: Disconnect screen requested for %s but current server is %s",
                      server.name, current_server != null ? current_server.name : "null");
                return;
            }

            // Check if we're already showing the disconnect screen for this server
            if (main_stack.get_visible_child_name() == "content" &&
                content_stack.get_visible_child_name() == "disconnect" &&
                disconnect_screen != null && disconnect_screen.server.id == server.id) {
                // Just update the existing screen state without animations
                debug("Already showing disconnect screen for %s, just updating state", server.name);
                disconnect_screen.update_for_server_state();
                return;
            }

            // Reuse existing disconnect screen if it exists for the same server, or create new one
            if (disconnect_screen == null || disconnect_screen.server.id != server.id) {
                // Remove existing disconnect screen if it's for a different server
                if (disconnect_screen != null && disconnect_screen.get_parent() != null) {
                    debug("Removing existing disconnect screen for server: %s (creating new one for %s)",
                          disconnect_screen.server.name, server.name);
                    content_stack.remove(disconnect_screen);
                    disconnect_screen.dispose();
                    disconnect_screen = null;
                }

                // Create new disconnect screen only if needed
                if (websocket_manager != null) {
                    debug("Creating new disconnect screen for server: %s", server.name);
                    disconnect_screen = new SysMedicUI.Widgets.DisconnectScreen(server, websocket_manager);

                    // Connect signals
                    disconnect_screen.reconnect_requested.connect((reconnect_server) => {
                        debug("Manual reconnect requested for %s", reconnect_server.name);
                    });

                    disconnect_screen.close_requested.connect(() => {
                        // Clear server selection and return to welcome screen
                        debug("Disconnect screen close requested for %s - clearing server selection", server.name);
                        current_ui_state = "";
                        is_transitioning = true;
                        main_stack.set_visible_child_name("welcome");
                        server_manager.set_current_server(null);
                        server_sidebar.clear_selection();

                        // Reset transition flag
                        Timeout.add(200, () => {
                            is_transitioning = false;
                            return false;
                        });
                    });

                    content_stack.add_named(disconnect_screen, "disconnect");
                }
            }

            // Update the screen for current server state (reuse existing screen)
            if (disconnect_screen != null) {
                disconnect_screen.update_for_server_state();

                // Batch stack transitions to prevent animation conflicts
                bool needs_main_switch = main_stack.get_visible_child_name() != "content";
                bool needs_content_switch = content_stack.get_visible_child_name() != "disconnect";

                if (needs_main_switch || needs_content_switch) {
                    // Disable transitions temporarily during rapid switching
                    var original_main_duration = main_stack.get_transition_duration();
                    var original_content_duration = content_stack.get_transition_duration();

                    if (is_transitioning) {
                        main_stack.set_transition_duration(0);
                        content_stack.set_transition_duration(0);
                    }

                    if (needs_main_switch) {
                        debug("Switching main_stack to content for disconnect screen");
                        main_stack.set_visible_child_name("content");
                    }
                    if (needs_content_switch) {
                        debug("Switching content_stack to disconnect");
                        content_stack.set_visible_child_name("disconnect");
                    }

                    // Restore transition durations
                    if (is_transitioning) {
                        Idle.add(() => {
                            main_stack.set_transition_duration(original_main_duration);
                            content_stack.set_transition_duration(original_content_duration);
                            return false;
                        });
                    }
                }
                disconnect_screen.show_all();
            }
        }

        private void update_user_panel_visibility() {
            if (user_panel == null || current_server == null) {
                return;
            }

            // Show user panel only when server is online (has valid connection)
            // Hide during CONNECTING, ERROR, and OFFLINE states
            bool should_show = current_server.status == Models.ServerStatus.ONLINE;

            if (should_show) {
                user_panel.show();
            } else {
                user_panel.hide();
            }
        }

        private void update_connection_status() {
            // Update UI to reflect current connection status
            if (current_server != null && websocket_manager != null) {
                bool is_connected = websocket_manager.is_server_connected(current_server);
                bool is_connecting = current_server.status == Models.ServerStatus.CONNECTING;
                debug("Connection status for %s: %s", current_server.name, is_connected ? "connected" : (is_connecting ? "connecting" : "disconnected"));

                // Update sidebar for current server
                if (server_sidebar != null) {
                    server_sidebar.update_server_item(current_server);
                }

                // Update compact server info if sidebar is hidden
                if (!sidebar_visible) {
                    update_compact_server_info();
                }
            }

            // Update header bar status to match footer
            if (header_status_icon != null && header_status_label != null) {
                if (current_server != null && websocket_manager != null) {
                    bool is_connected = websocket_manager.is_server_connected(current_server);
                    bool is_connecting = current_server.status == Models.ServerStatus.CONNECTING;

                    if (is_connected) {
                        // Show connected status
                        header_status_icon.set_from_icon_name("network-wired-symbolic", Gtk.IconSize.BUTTON);
                        header_status_icon.get_style_context().remove_class("server-offline");
                        header_status_icon.get_style_context().remove_class("server-connecting");
                        header_status_icon.get_style_context().remove_class("server-error");
                        header_status_icon.get_style_context().add_class("server-online");

                        header_status_label.set_text("Connected");
                        header_status_label.get_style_context().remove_class("dim-label");
                    } else if (is_connecting) {
                        // Show connecting status
                        header_status_icon.set_from_icon_name("network-wireless-acquiring-symbolic", Gtk.IconSize.BUTTON);
                        header_status_icon.get_style_context().remove_class("server-online");
                        header_status_icon.get_style_context().remove_class("server-offline");
                        header_status_icon.get_style_context().remove_class("server-error");
                        header_status_icon.get_style_context().add_class("server-connecting");

                        header_status_label.set_text("Connecting...");
                        header_status_label.get_style_context().remove_class("dim-label");
                    } else {
                        // Show disconnected status
                        header_status_icon.set_from_icon_name("network-wireless-offline-symbolic", Gtk.IconSize.BUTTON);
                        header_status_icon.get_style_context().remove_class("server-online");
                        header_status_icon.get_style_context().remove_class("server-connecting");
                        header_status_icon.get_style_context().remove_class("server-error");
                        header_status_icon.get_style_context().add_class("server-offline");

                        header_status_label.set_text("Not connected");
                        header_status_label.get_style_context().add_class("dim-label");
                    }
                } else {
                    // No server selected
                    header_status_icon.set_from_icon_name("network-wireless-offline-symbolic", Gtk.IconSize.BUTTON);
                    header_status_icon.get_style_context().remove_class("server-online");
                    header_status_icon.get_style_context().remove_class("server-connecting");
                    header_status_icon.get_style_context().remove_class("server-error");
                    header_status_icon.get_style_context().add_class("server-offline");

                    header_status_label.set_text("No server selected");
                    header_status_label.get_style_context().add_class("dim-label");
                }
            }
        }

        public override void destroy() {
            cleanup();
            if (websocket_manager != null) {
                websocket_manager.cleanup();
            }
            base.destroy();
        }
    }
}
