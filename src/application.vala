using Gtk;
using GLib;

namespace SysMedicUI {
    public class Application : Gtk.Application {
        public const string APP_ID = "io.github.sysmedic.SysMedicUI";
        public const string APP_NAME = "SysMedic UI";
        public const string VERSION = "1.0.0";

        private MainWindow? main_window = null;
        private Services.ServerManager? server_manager = null;
        private Services.WebSocketManager? websocket_manager = null;
        private Services.ApiClient? api_client = null;

        public Application() {
            Object(
                application_id: APP_ID,
                flags: GLib.ApplicationFlags.HANDLES_COMMAND_LINE
            );
        }

        protected override void activate() {
            if (main_window == null) {
                // Initialize services
                server_manager = new Services.ServerManager();
                api_client = new Services.ApiClient();
                websocket_manager = new Services.WebSocketManager(server_manager);

                // Connect WebSocket manager to API client
                api_client.set_websocket_manager(websocket_manager);

                // Create main window
                main_window = new MainWindow(this, server_manager, websocket_manager);
                main_window.set_api_client(api_client);
                main_window.set_default_size(1200, 800);
                main_window.set_position(Gtk.WindowPosition.CENTER);

                // Set up theme detection first
                setup_theme();

                // Load application CSS
                load_css();

                // Set up application menu
                setup_app_menu();
            }

            main_window.present();
        }

        protected override int command_line(ApplicationCommandLine command_line) {
            var args = command_line.get_arguments();
            bool show_debug = false;
            bool show_help = false;

            // Parse command line arguments (skip the first argument which is the program name)
            for (int i = 1; i < args.length; i++) {
                var arg = args[i];
                if (arg == "--debug" || arg == "-d") {
                    show_debug = true;
                } else if (arg == "--help" || arg == "-h") {
                    show_help = true;
                } else if (arg.has_prefix("sysmedic://")) {
                    // Handle sysmedic:// URL
                    activate();
                    handle_sysmedic_url(arg);
                    return 0;
                } else if (arg.has_prefix("-")) {
                    // Unknown option
                    printerr("Unknown option: %s\n", arg);
                    print_help(command_line);
                    return 1;
                }
            }

            // Show help if requested
            if (show_help) {
                print_help(command_line);
                return 0;
            }

            activate();

            // Show debug window if requested
            if (show_debug && main_window != null) {
                main_window.show_debug_window_on_startup();
            }

            return 0;
        }

        private void print_help(ApplicationCommandLine command_line) {
            print("Usage: sysmedic-ui [OPTIONS] [sysmedic://URL]\n");
            print("\n");
            print("SysMedic UI - System monitoring dashboard for Linux servers\n");
            print("\n");
            print("Options:\n");
            print("  -d, --debug    Show debug console window on startup\n");
            print("  -h, --help     Show this help message\n");
            print("\n");
            print("Arguments:\n");
            print("  sysmedic://URL Open the application with a server URL\n");
            print("                 (opens add server dialog with pre-filled URL)\n");
            print("\n");
            print("Examples:\n");
            print("  sysmedic-ui --debug\n");
            print("  sysmedic-ui sysmedic://example.com:8060\n");
        }

        private void handle_sysmedic_url(string url) {
            if (main_window != null) {
                main_window.show_add_server_dialog_with_url(url);
            }
        }

        protected override void startup() {
            base.startup();

            // Set up application-wide actions
            setup_actions();
        }

        private void setup_actions() {
            // Add Server action
            var add_server_action = new SimpleAction("add_server", null);
            add_server_action.activate.connect(() => {
                if (main_window != null) {
                    main_window.show_add_server_dialog();
                }
            });
            add_action(add_server_action);

            // Remove Server action
            var remove_server_action = new SimpleAction("remove_server", null);
            remove_server_action.activate.connect(() => {
                if (main_window != null) {
                    main_window.remove_current_server();
                }
            });
            add_action(remove_server_action);

            // Refresh action
            var refresh_action = new SimpleAction("refresh", null);
            refresh_action.activate.connect(() => {
                if (main_window != null) {
                    main_window.refresh_current_server();
                }
            });
            add_action(refresh_action);

            // Preferences action
            var preferences_action = new SimpleAction("preferences", null);
            preferences_action.activate.connect(show_preferences_dialog);
            add_action(preferences_action);

            // About action
            var about_action = new SimpleAction("about", null);
            about_action.activate.connect(show_about_dialog);
            add_action(about_action);

            // Quit action
            var quit_action = new SimpleAction("quit", null);
            quit_action.activate.connect(() => {
                quit();
            });
            add_action(quit_action);

            // Set keyboard accelerators
            string[] refresh_accels = {"F5", "<Ctrl>r"};
            set_accels_for_action("app.refresh", refresh_accels);

            string[] add_server_accels = {"<Ctrl>n"};
            set_accels_for_action("app.add_server", add_server_accels);

            string[] remove_server_accels = {"Delete", "<Ctrl>d"};
            set_accels_for_action("app.remove_server", remove_server_accels);

            string[] quit_accels = {"<Ctrl>q"};
            set_accels_for_action("app.quit", quit_accels);
        }

        private void setup_app_menu() {
            var builder = new Gtk.Builder();

            try {
                builder.add_from_string("""
                    <?xml version="1.0" encoding="UTF-8"?>
                    <interface>
                        <menu id="app-menu">
                            <section>
                                <item>
                                    <attribute name="label">Add Server</attribute>
                                    <attribute name="action">app.add_server</attribute>
                                </item>
                                <item>
                                    <attribute name="label">Remove Server</attribute>
                                    <attribute name="action">app.remove_server</attribute>
                                </item>
                                <item>
                                    <attribute name="label">Refresh</attribute>
                                    <attribute name="action">app.refresh</attribute>
                                </item>
                            </section>
                            <section>
                                <item>
                                    <attribute name="label">Preferences</attribute>
                                    <attribute name="action">app.preferences</attribute>
                                </item>
                            </section>
                            <section>
                                <item>
                                    <attribute name="label">About</attribute>
                                    <attribute name="action">app.about</attribute>
                                </item>
                                <item>
                                    <attribute name="label">Quit</attribute>
                                    <attribute name="action">app.quit</attribute>
                                </item>
                            </section>
                        </menu>
                    </interface>
                """, -1);

                var app_menu = builder.get_object("app-menu") as MenuModel;
                set_app_menu(app_menu);
            } catch (Error e) {
                warning("Failed to load app menu: %s", e.message);
            }
        }

        private void setup_theme() {
            // Load saved theme config first
            load_theme_config();

            // Respect system theme preference
            var settings = Gtk.Settings.get_default();

            // Let GTK automatically detect and apply system theme
            // This ensures dark mode is properly supported
            var theme_name = settings.gtk_theme_name;
            var prefer_dark = settings.gtk_application_prefer_dark_theme;

            // Force application to prefer dark theme if system uses it
            if (!prefer_dark) {
                // Check if system theme name suggests dark mode
                if (theme_name != null &&
                    (theme_name.contains("dark") || theme_name.contains("Dark"))) {
                    settings.gtk_application_prefer_dark_theme = true;
                }
            }
        }

        private void load_css() {
            var css_provider = new Gtk.CssProvider();

            try {
                // Try to load from resources first
                css_provider.load_from_resource("/io/github/sysmedic/SysMedicUI/css/style.css");
            } catch (Error e) {
                // Fallback to minimal theme-aware styling
                try {
                    css_provider.load_from_data("""
                        /* Minimal fallback - use system theme colors */
                        .server-online {
                            color: @success_color;
                            font-weight: 500;
                        }

                        .server-offline {
                            color: @warning_color;
                            font-weight: 500;
                        }

                        .server-error {
                            color: @error_color;
                            font-weight: 500;
                        }

                        .metric-card {
                            background-color: @theme_base_color;
                            border: 1px solid @borders;
                            border-radius: 6px;
                            padding: 16px;
                            margin: 4px;
                            transition: all 200ms ease-in-out;
                            -gtk-outline-radius: 6px;
                            cursor: grab;
                        }

                        .metric-card:hover,
                        .metric-card.hover {
                            border-color: @theme_selected_bg_color;
                            box-shadow: 0 2px 8px rgba(0, 0, 0, 0.1);
                        }

                        .metric-card.dragging {
                            opacity: 0.7;
                            box-shadow: 0 4px 16px rgba(0, 0, 0, 0.2);
                        }

                        .sidebar {
                            background-color: @theme_base_color;
                            border-right: 1px solid @borders;
                        }

                        /* Define semantic colors if not available */
                        @define-color success_color #26a269;
                        @define-color warning_color #f6d32d;
                        @define-color error_color #e01b24;
                    """, -1);
                } catch (Error css_error) {
                    warning("Failed to load CSS: %s", css_error.message);
                }
            }

            var screen = Gdk.Screen.get_default();
            Gtk.StyleContext.add_provider_for_screen(
                screen,
                css_provider,
                Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
            );
        }

        private void show_preferences_dialog() {
            if (main_window == null) return;

            var preferences_dialog = new SysMedicUI.Widgets.PreferencesDialog(main_window);
            preferences_dialog.settings_changed.connect(() => {
                // Handle settings changes here if needed
                debug("Preferences settings have been changed");
            });

            preferences_dialog.show_all();
            var response = preferences_dialog.run();

            if (response == Gtk.ResponseType.APPLY) {
                debug("Preferences applied");
                // You can access the settings here:
                // bool auto_refresh = preferences_dialog.get_auto_refresh();
                // int refresh_interval = preferences_dialog.get_refresh_interval();
                // etc.
            }

            preferences_dialog.destroy();
        }

        private void load_theme_config() {
            try {
                string config_dir = Environment.get_user_config_dir();
                string app_config_dir = Path.build_filename(config_dir, "sysmedic-ui");
                string config_path = Path.build_filename(app_config_dir, "preferences.conf");

                var key_file = new KeyFile();

                if (key_file.load_from_file(config_path, KeyFileFlags.NONE)) {
                    if (key_file.has_key("theme", "dark_mode")) {
                        bool dark_mode = key_file.get_boolean("theme", "dark_mode");
                        var gtk_settings = Gtk.Settings.get_default();
                        gtk_settings.gtk_application_prefer_dark_theme = dark_mode;
                        debug("Loaded theme preference: %s", dark_mode ? "dark" : "light");
                    }
                }
            } catch (Error e) {
                debug("Failed to load theme config: %s", e.message);
            }
        }

        private void show_about_dialog() {
            var dialog = new Gtk.Dialog.with_buttons(
                "About " + APP_NAME,
                main_window,
                Gtk.DialogFlags.MODAL | Gtk.DialogFlags.DESTROY_WITH_PARENT,
                "Close", Gtk.ResponseType.CLOSE
            );

            dialog.set_default_size(500, 650);
            var content = dialog.get_content_area();
            content.set_spacing(0);

            // Header with icon and title (outside tabs)
            var header_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
            header_box.set_halign(Gtk.Align.CENTER);
            header_box.set_margin_start(24);
            header_box.set_margin_end(24);
            header_box.set_margin_top(16);
            header_box.set_margin_bottom(16);

            var icon = new Gtk.Image.from_icon_name("system-monitor", Gtk.IconSize.DIALOG);
            icon.set_pixel_size(64);
            header_box.pack_start(icon, false, false, 0);

            var title_label = new Gtk.Label(null);
            title_label.set_markup("<span size='x-large' weight='bold'>" + APP_NAME + "</span>");
            header_box.pack_start(title_label, false, false, 0);

            var version_label = new Gtk.Label("Version " + VERSION);
            version_label.get_style_context().add_class("dim-label");
            header_box.pack_start(version_label, false, false, 0);

            content.pack_start(header_box, false, false, 0);

            // Create notebook with tabs
            var notebook = new Gtk.Notebook();
            notebook.set_tab_pos(Gtk.PositionType.TOP);

            // About Tab
            var about_tab = create_about_tab();
            notebook.append_page(about_tab, new Gtk.Label("About"));

            // Credits & Donations Tab
            var credits_tab = create_credits_tab();
            notebook.append_page(credits_tab, new Gtk.Label("Credits & Donations"));

            content.pack_start(notebook, true, true, 0);

            dialog.response.connect((response_id) => {
                dialog.destroy();
            });

            dialog.show_all();
        }

        private Gtk.Widget create_about_tab() {
            var scrolled = new Gtk.ScrolledWindow(null, null);
            scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);

            var box = new Gtk.Box(Gtk.Orientation.VERTICAL, 16);
            box.set_margin_start(24);
            box.set_margin_end(24);
            box.set_margin_top(16);
            box.set_margin_bottom(16);

            // Description
            var desc_label = new Gtk.Label("Cross-platform Linux server monitoring GUI for SysMedic");
            desc_label.set_line_wrap(true);
            desc_label.set_justify(Gtk.Justification.CENTER);
            box.pack_start(desc_label, false, false, 0);

            // Links
            var links_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 16);
            links_box.set_halign(Gtk.Align.CENTER);

            var github_button = new Gtk.LinkButton.with_label(
                "https://github.com/ahur-system/sysmedic",
                "GitHub Repository"
            );
            links_box.pack_start(github_button, false, false, 0);

            box.pack_start(links_box, false, false, 0);

            // Copyright
            var copyright_label = new Gtk.Label("Copyright © 2024 • MIT License");
            copyright_label.get_style_context().add_class("dim-label");
            copyright_label.set_halign(Gtk.Align.CENTER);
            box.pack_start(copyright_label, false, false, 0);

            scrolled.add(box);
            return scrolled;
        }

        private Gtk.Widget create_credits_tab() {
            var scrolled = new Gtk.ScrolledWindow(null, null);
            scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);

            var box = new Gtk.Box(Gtk.Orientation.VERTICAL, 16);
            box.set_margin_start(24);
            box.set_margin_end(24);
            box.set_margin_top(16);
            box.set_margin_bottom(16);

            // Authors section
            var authors_frame = create_info_section("Authors",
                "Ali Khaleghi <apps.khaleghi@gmail.com>\nSysMedic Team");
            box.pack_start(authors_frame, false, false, 0);

            // Support & Donations section
            var donations_frame = create_donations_section();
            box.pack_start(donations_frame, false, false, 0);

            scrolled.add(box);
            return scrolled;
        }

        private Gtk.Widget create_info_section(string title, string content) {
            var frame = new Gtk.Frame(null);
            frame.get_style_context().add_class("info-section");

            var box = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
            box.set_margin_start(12);
            box.set_margin_end(12);
            box.set_margin_top(8);
            box.set_margin_bottom(8);

            var title_label = new Gtk.Label(null);
            title_label.set_markup("<span weight='bold'>" + title + "</span>");
            title_label.set_halign(Gtk.Align.START);
            box.pack_start(title_label, false, false, 0);

            var content_label = new Gtk.Label(content);
            content_label.set_halign(Gtk.Align.START);
            content_label.set_line_wrap(true);
            box.pack_start(content_label, false, false, 0);

            frame.add(box);
            return frame;
        }

        private Gtk.Widget create_donations_section() {
            var frame = new Gtk.Frame(null);
            frame.get_style_context().add_class("donations-section");

            var box = new Gtk.Box(Gtk.Orientation.VERTICAL, 12);
            box.set_margin_start(12);
            box.set_margin_end(12);
            box.set_margin_top(8);
            box.set_margin_bottom(8);

            // Title
            var title_label = new Gtk.Label(null);
            title_label.set_markup("<span weight='bold'>Support &amp; Donations</span>");
            title_label.set_halign(Gtk.Align.START);
            box.pack_start(title_label, false, false, 0);

            // Description
            var desc_text = "This application is free, open-source, and built to help the community. " +
                           "It has no big company backing it—only time, effort, and personal resources.\n\n" +
                           "If you find it useful, please consider contributing. Your support helps cover " +
                           "hosting, development, and maintenance, keeping the project alive for everyone.";
            var desc_label = new Gtk.Label(desc_text);
            desc_label.set_line_wrap(true);
            desc_label.set_justify(Gtk.Justification.LEFT);
            desc_label.set_halign(Gtk.Align.START);
            box.pack_start(desc_label, false, false, 0);

            // Cryptocurrency section
            var crypto_title = new Gtk.Label(null);
            crypto_title.set_markup("<span weight='600'>Cryptocurrency Donations</span>");
            crypto_title.set_halign(Gtk.Align.START);
            box.pack_start(crypto_title, false, false, 0);

            // Crypto buttons
            var crypto_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 6);

            var bitcoin_button = create_crypto_button("₿", "Bitcoin", "bc1q8v3jruqnlzyvd035g2nr96c95dchmxzhdkrvms");
            crypto_box.pack_start(bitcoin_button, false, false, 0);

            var ethereum_button = create_crypto_button("Ξ", "Ethereum", "0x742d35Cc6634C0532925a3b8D6Cf374f6E6c0E98");
            crypto_box.pack_start(ethereum_button, false, false, 0);

            var litecoin_button = create_crypto_button("Ł", "Litecoin", "LTC1Q9V7Q2V0X3L7Z2Y5Z6N8C2X7B3K9L4R0P3W2");
            crypto_box.pack_start(litecoin_button, false, false, 0);

            box.pack_start(crypto_box, false, false, 0);

            // Help text
            var help_label = new Gtk.Label("Click on any cryptocurrency button above to copy the donation address to your clipboard.");
            help_label.set_line_wrap(true);
            help_label.get_style_context().add_class("dim-label");
            help_label.set_halign(Gtk.Align.START);
            box.pack_start(help_label, false, false, 0);

            frame.add(box);
            return frame;
        }

        private Gtk.Widget create_crypto_button(string symbol, string name, string address) {
            var button = new Gtk.Button();
            button.get_style_context().add_class("crypto-button");

            var box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
            box.set_margin_start(8);
            box.set_margin_end(8);
            box.set_margin_top(6);
            box.set_margin_bottom(6);

            var symbol_label = new Gtk.Label(symbol);
            symbol_label.get_style_context().add_class("crypto-symbol");
            box.pack_start(symbol_label, false, false, 0);

            var name_label = new Gtk.Label(name);
            name_label.set_halign(Gtk.Align.START);
            box.pack_start(name_label, true, true, 0);

            var copy_icon = new Gtk.Image.from_icon_name("edit-copy-symbolic", Gtk.IconSize.SMALL_TOOLBAR);
            copy_icon.get_style_context().add_class("dim-label");
            box.pack_end(copy_icon, false, false, 0);

            button.add(box);

            button.clicked.connect(() => {
                copy_to_clipboard(address, name);
            });

            return button;
        }

        private void copy_to_clipboard(string text, string crypto_name) {
            var clipboard = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD);
            clipboard.set_text(text, -1);

            // Show a brief toast notification
            if (main_window != null) {
                show_toast_notification(crypto_name + " address copied to clipboard!");
            }
        }

        private void show_toast_notification(string message) {
            // Simple notification - in a real app you might want a more sophisticated toast
            var notification = new Notification("SysMedic UI");
            notification.set_body(message);
            notification.set_icon(new ThemedIcon("edit-copy-symbolic"));
            send_notification("clipboard", notification);
        }

        public override bool dbus_register(DBusConnection connection, string object_path) throws Error {
            base.dbus_register(connection, object_path);
            return true;
        }

        public override void dbus_unregister(DBusConnection connection, string object_path) {
            base.dbus_unregister(connection, object_path);
        }

        protected override void shutdown() {
            if (server_manager != null) {
                server_manager.save_servers();
            }
            base.shutdown();
        }
    }
}
