using Gtk;

namespace SysMedicUI.Widgets {
    public class PreferencesDialog : Gtk.Dialog {
        private Gtk.Stack content_stack;
        private Gtk.StackSwitcher stack_switcher;
        private Gtk.Switch auto_refresh_switch;
        private Gtk.SpinButton refresh_interval_spin;
        private Gtk.Switch auto_connect_switch;
        private Gtk.Switch dark_mode_switch;
        private Gtk.Settings gtk_settings;
        private bool original_dark_mode;
        private bool current_dark_mode;
        private bool updating_theme = false;
        private Gtk.Switch show_notifications_switch;
        private Gtk.SpinButton connection_timeout_spin;
        private Gtk.Entry default_username_entry;
        private Gtk.SpinButton default_port_spin;
        private Gtk.Switch enable_debug_switch;
        private Gtk.Switch auto_scroll_debug_switch;

        public signal void settings_changed();

        public PreferencesDialog(Gtk.Window parent) {
            Object(
                title: "Preferences",
                transient_for: parent,
                modal: true,
                window_position: Gtk.WindowPosition.CENTER_ON_PARENT,
                default_width: 600,
                default_height: 450,
                resizable: true
            );

            set_size_request(600, 450);

            gtk_settings = Gtk.Settings.get_default();
            setup_dialog();
            setup_content();
            load_settings();

            // Handle dialog close without apply
            delete_event.connect(() => {
                cancel_settings();
                return false;
            });
        }

        private void setup_dialog() {
            set_border_width(0);
            get_style_context().add_class("preferences-dialog");

            // Remove default buttons and add custom ones
            var button_box = get_action_area() as Gtk.ButtonBox;
            button_box.set_layout(Gtk.ButtonBoxStyle.END);
            button_box.set_spacing(6);
            button_box.set_margin_top(12);
            button_box.set_margin_bottom(12);
            button_box.set_margin_start(12);
            button_box.set_margin_end(12);

            var cancel_button = new Gtk.Button.with_label("Cancel");
            cancel_button.clicked.connect(() => {
                cancel_settings();
                response(Gtk.ResponseType.CANCEL);
            });

            var apply_button = new Gtk.Button.with_label("Apply");
            apply_button.get_style_context().add_class("suggested-action");
            apply_button.clicked.connect(() => {
                save_settings();
                settings_changed();
                response(Gtk.ResponseType.APPLY);
            });

            add_action_widget(cancel_button, Gtk.ResponseType.CANCEL);
            add_action_widget(apply_button, Gtk.ResponseType.APPLY);
        }

        private void setup_content() {
            var main_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
            main_box.set_vexpand(true);
            main_box.set_hexpand(true);

            // Create stack switcher (top tabs)
            stack_switcher = new Gtk.StackSwitcher();
            stack_switcher.set_halign(Gtk.Align.CENTER);
            stack_switcher.set_margin_top(12);
            stack_switcher.set_margin_bottom(12);
            stack_switcher.get_style_context().add_class("preferences-tabs");

            // Create stack for content pages
            content_stack = new Gtk.Stack();
            content_stack.set_transition_type(Gtk.StackTransitionType.SLIDE_LEFT_RIGHT);
            content_stack.set_transition_duration(250);
            content_stack.set_vexpand(true);
            content_stack.set_hexpand(true);

            // Connect stack switcher to stack
            stack_switcher.set_stack(content_stack);

            // Add pages
            setup_general_page();
            setup_connection_page();
            setup_appearance_page();
            setup_debug_page();

            main_box.pack_start(stack_switcher, false, false, 0);
            main_box.pack_start(content_stack, true, true, 0);

            get_content_area().add(main_box);
            get_content_area().set_border_width(0);
        }

        private void setup_general_page() {
            var page = new Gtk.Grid();
            page.set_margin_top(24);
            page.set_margin_bottom(24);
            page.set_margin_start(48);
            page.set_margin_end(48);
            page.set_row_spacing(12);
            page.set_column_spacing(12);

            // Auto refresh section
            var auto_refresh_label = new Gtk.Label("Auto Refresh");
            auto_refresh_label.set_halign(Gtk.Align.START);
            auto_refresh_label.get_style_context().add_class("preferences-section-title");
            page.attach(auto_refresh_label, 0, 0, 2, 1);

            auto_refresh_switch = new Gtk.Switch();
            auto_refresh_switch.set_halign(Gtk.Align.END);
            auto_refresh_switch.set_valign(Gtk.Align.CENTER);

            var auto_refresh_desc = new Gtk.Label("Automatically refresh server metrics");
            auto_refresh_desc.set_halign(Gtk.Align.START);
            auto_refresh_desc.get_style_context().add_class("dim-label");

            page.attach(auto_refresh_desc, 0, 1, 1, 1);
            page.attach(auto_refresh_switch, 1, 1, 1, 1);

            // Refresh interval
            var interval_label = new Gtk.Label("Refresh Interval");
            interval_label.set_halign(Gtk.Align.START);
            interval_label.set_margin_start(12);

            refresh_interval_spin = new Gtk.SpinButton.with_range(1, 60, 1);
            refresh_interval_spin.set_halign(Gtk.Align.END);
            refresh_interval_spin.set_valign(Gtk.Align.CENTER);

            var interval_unit = new Gtk.Label("seconds");
            interval_unit.set_halign(Gtk.Align.START);
            interval_unit.get_style_context().add_class("dim-label");

            var interval_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
            interval_box.pack_start(refresh_interval_spin, false, false, 0);
            interval_box.pack_start(interval_unit, false, false, 0);

            page.attach(interval_label, 0, 2, 1, 1);
            page.attach(interval_box, 1, 2, 1, 1);

            // Notifications section
            var notifications_spacer = new Gtk.Label("");
            notifications_spacer.set_margin_top(12);
            page.attach(notifications_spacer, 0, 3, 2, 1);

            var notifications_label = new Gtk.Label("Notifications");
            notifications_label.set_halign(Gtk.Align.START);
            notifications_label.get_style_context().add_class("preferences-section-title");
            page.attach(notifications_label, 0, 4, 2, 1);

            show_notifications_switch = new Gtk.Switch();
            show_notifications_switch.set_halign(Gtk.Align.END);
            show_notifications_switch.set_valign(Gtk.Align.CENTER);

            var notifications_desc = new Gtk.Label("Show system notifications for alerts");
            notifications_desc.set_halign(Gtk.Align.START);
            notifications_desc.get_style_context().add_class("dim-label");

            page.attach(notifications_desc, 0, 5, 1, 1);
            page.attach(show_notifications_switch, 1, 5, 1, 1);

            // Bind refresh interval sensitivity to auto refresh switch
            auto_refresh_switch.bind_property("active", refresh_interval_spin, "sensitive", BindingFlags.SYNC_CREATE);
            auto_refresh_switch.bind_property("active", interval_label, "sensitive", BindingFlags.SYNC_CREATE);

            content_stack.add_titled(page, "general", "General");
        }

        private void setup_connection_page() {
            var page = new Gtk.Grid();
            page.set_margin_top(24);
            page.set_margin_bottom(24);
            page.set_margin_start(48);
            page.set_margin_end(48);
            page.set_row_spacing(12);
            page.set_column_spacing(12);

            // Auto connect section
            var auto_connect_label = new Gtk.Label("Auto Connect");
            auto_connect_label.set_halign(Gtk.Align.START);
            auto_connect_label.get_style_context().add_class("preferences-section-title");
            page.attach(auto_connect_label, 0, 0, 2, 1);

            auto_connect_switch = new Gtk.Switch();
            auto_connect_switch.set_halign(Gtk.Align.END);
            auto_connect_switch.set_valign(Gtk.Align.CENTER);

            var auto_connect_desc = new Gtk.Label("Automatically connect to servers on startup");
            auto_connect_desc.set_halign(Gtk.Align.START);
            auto_connect_desc.get_style_context().add_class("dim-label");

            page.attach(auto_connect_desc, 0, 1, 1, 1);
            page.attach(auto_connect_switch, 1, 1, 1, 1);

            // Connection timeout
            var timeout_label = new Gtk.Label("Connection Timeout");
            timeout_label.set_halign(Gtk.Align.START);

            connection_timeout_spin = new Gtk.SpinButton.with_range(5, 120, 5);
            connection_timeout_spin.set_halign(Gtk.Align.END);
            connection_timeout_spin.set_valign(Gtk.Align.CENTER);

            var timeout_unit = new Gtk.Label("seconds");
            timeout_unit.set_halign(Gtk.Align.START);
            timeout_unit.get_style_context().add_class("dim-label");

            var timeout_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
            timeout_box.pack_start(connection_timeout_spin, false, false, 0);
            timeout_box.pack_start(timeout_unit, false, false, 0);

            page.attach(timeout_label, 0, 2, 1, 1);
            page.attach(timeout_box, 1, 2, 1, 1);

            // Default settings section
            var defaults_spacer = new Gtk.Label("");
            defaults_spacer.set_margin_top(12);
            page.attach(defaults_spacer, 0, 3, 2, 1);

            var defaults_label = new Gtk.Label("Default Settings");
            defaults_label.set_halign(Gtk.Align.START);
            defaults_label.get_style_context().add_class("preferences-section-title");
            page.attach(defaults_label, 0, 4, 2, 1);

            // Default username
            var username_label = new Gtk.Label("Default Username");
            username_label.set_halign(Gtk.Align.START);

            default_username_entry = new Gtk.Entry();
            default_username_entry.set_placeholder_text("Enter default username");
            default_username_entry.set_halign(Gtk.Align.FILL);
            default_username_entry.set_hexpand(true);

            page.attach(username_label, 0, 5, 1, 1);
            page.attach(default_username_entry, 1, 5, 1, 1);

            // Default port
            var port_label = new Gtk.Label("Default Port");
            port_label.set_halign(Gtk.Align.START);

            default_port_spin = new Gtk.SpinButton.with_range(1, 65535, 1);
            default_port_spin.set_halign(Gtk.Align.END);
            default_port_spin.set_valign(Gtk.Align.CENTER);
            default_port_spin.set_value(22);

            page.attach(port_label, 0, 6, 1, 1);
            page.attach(default_port_spin, 1, 6, 1, 1);

            content_stack.add_titled(page, "connection", "Connection");
        }

        private void setup_appearance_page() {
            var page = new Gtk.Grid();
            page.set_margin_top(24);
            page.set_margin_bottom(24);
            page.set_margin_start(48);
            page.set_margin_end(48);
            page.set_row_spacing(12);
            page.set_column_spacing(12);

            // Theme section
            var theme_label = new Gtk.Label("Theme");
            theme_label.set_halign(Gtk.Align.START);
            theme_label.get_style_context().add_class("preferences-section-title");
            page.attach(theme_label, 0, 0, 2, 1);

            dark_mode_switch = new Gtk.Switch();
            dark_mode_switch.set_halign(Gtk.Align.END);
            dark_mode_switch.set_valign(Gtk.Align.CENTER);

            // Apply immediately for preview, but track for cancel
            dark_mode_switch.notify["active"].connect(() => {
                if (!updating_theme) {
                    current_dark_mode = dark_mode_switch.get_active();
                    apply_theme_preview();
                }
            });

            var dark_mode_desc = new Gtk.Label("Use dark theme");
            dark_mode_desc.set_halign(Gtk.Align.START);
            dark_mode_desc.get_style_context().add_class("dim-label");

            page.attach(dark_mode_desc, 0, 1, 1, 1);
            page.attach(dark_mode_switch, 1, 1, 1, 1);

            // Current theme info
            var current_theme_label = new Gtk.Label("Current Theme");
            current_theme_label.set_halign(Gtk.Align.START);
            current_theme_label.set_margin_start(12);
            current_theme_label.set_margin_top(12);

            var current_theme_info = new Gtk.Label("");
            current_theme_info.set_halign(Gtk.Align.START);
            current_theme_info.get_style_context().add_class("dim-label");
            current_theme_info.set_margin_start(12);
            current_theme_info.set_markup("<i>Loading theme information...</i>");

            page.attach(current_theme_label, 0, 2, 2, 1);
            page.attach(current_theme_info, 0, 3, 2, 1);

            // Update theme info after a short delay
            Timeout.add(100, () => {
                update_theme_info(current_theme_info);
                return false;
            });

            // Info about theme behavior
            var theme_note = new Gtk.Label("Changes apply immediately. This overrides the system theme preference for this application.");
            theme_note.set_halign(Gtk.Align.START);
            theme_note.set_line_wrap(true);
            theme_note.set_max_width_chars(50);
            theme_note.get_style_context().add_class("dim-label");
            theme_note.set_margin_top(12);

            page.attach(theme_note, 0, 4, 2, 1);

            content_stack.add_titled(page, "appearance", "Appearance");
        }

        private void setup_debug_page() {
            var page = new Gtk.Grid();
            page.set_margin_top(24);
            page.set_margin_bottom(24);
            page.set_margin_start(48);
            page.set_margin_end(48);
            page.set_row_spacing(12);
            page.set_column_spacing(12);

            // Debug section
            var debug_label = new Gtk.Label("Debug Options");
            debug_label.set_halign(Gtk.Align.START);
            debug_label.get_style_context().add_class("preferences-section-title");
            page.attach(debug_label, 0, 0, 2, 1);

            enable_debug_switch = new Gtk.Switch();
            enable_debug_switch.set_halign(Gtk.Align.END);
            enable_debug_switch.set_valign(Gtk.Align.CENTER);

            var debug_desc = new Gtk.Label("Enable debug logging and console");
            debug_desc.set_halign(Gtk.Align.START);
            debug_desc.get_style_context().add_class("dim-label");

            page.attach(debug_desc, 0, 1, 1, 1);
            page.attach(enable_debug_switch, 1, 1, 1, 1);

            // Auto scroll debug
            auto_scroll_debug_switch = new Gtk.Switch();
            auto_scroll_debug_switch.set_halign(Gtk.Align.END);
            auto_scroll_debug_switch.set_valign(Gtk.Align.CENTER);

            var auto_scroll_desc = new Gtk.Label("Auto-scroll debug console");
            auto_scroll_desc.set_halign(Gtk.Align.START);
            auto_scroll_desc.get_style_context().add_class("dim-label");
            auto_scroll_desc.set_margin_start(12);

            page.attach(auto_scroll_desc, 0, 2, 1, 1);
            page.attach(auto_scroll_debug_switch, 1, 2, 1, 1);

            // Bind auto scroll sensitivity to debug switch
            enable_debug_switch.bind_property("active", auto_scroll_debug_switch, "sensitive", BindingFlags.SYNC_CREATE);
            enable_debug_switch.bind_property("active", auto_scroll_desc, "sensitive", BindingFlags.SYNC_CREATE);

            // Warning about debug mode
            var debug_warning = new Gtk.Label("Warning: Debug mode may impact performance and should only be enabled when troubleshooting issues.");
            debug_warning.set_halign(Gtk.Align.START);
            debug_warning.set_line_wrap(true);
            debug_warning.set_max_width_chars(50);
            debug_warning.get_style_context().add_class("dim-label");
            debug_warning.set_margin_top(12);

            page.attach(debug_warning, 0, 3, 2, 1);

            content_stack.add_titled(page, "debug", "Debug");
        }

        private void load_settings() {
            // Load settings from config file
            load_config_file();

            // Set default values for settings not in config
            auto_refresh_switch.set_active(true);
            refresh_interval_spin.set_value(5.0);
            auto_connect_switch.set_active(false);

            // Set dark mode switch based on current GTK theme and saved config
            detect_current_theme();

            show_notifications_switch.set_active(true);
            connection_timeout_spin.set_value(30.0);
            default_username_entry.set_text("");
            default_port_spin.set_value(22);
            enable_debug_switch.set_active(false);
            auto_scroll_debug_switch.set_active(true);
        }

        private void detect_current_theme() {
            // Check current GTK theme preference
            string theme_name = gtk_settings.gtk_theme_name ?? "";
            bool prefer_dark = gtk_settings.gtk_application_prefer_dark_theme;

            // Set switch state based on current theme
            original_dark_mode = prefer_dark || theme_name.down().contains("dark");
            current_dark_mode = original_dark_mode;
            updating_theme = true;
            dark_mode_switch.set_active(original_dark_mode);
            updating_theme = false;
        }

        private void apply_theme_preview() {
            // Apply theme immediately for preview
            gtk_settings.gtk_application_prefer_dark_theme = current_dark_mode;
            debug("Theme preview applied: %s", current_dark_mode ? "dark" : "light");
        }

        private void apply_theme_change() {
            // Apply theme preference (already applied for preview)
            gtk_settings.gtk_application_prefer_dark_theme = current_dark_mode;

            // Update original value after successful apply
            original_dark_mode = current_dark_mode;
            debug("Theme applied and saved: %s", current_dark_mode ? "dark" : "light");
        }

        private void update_theme_info(Gtk.Label info_label) {
            string theme_name = gtk_settings.gtk_theme_name ?? "Unknown";
            bool prefer_dark = gtk_settings.gtk_application_prefer_dark_theme;
            string icon_theme = gtk_settings.gtk_icon_theme_name ?? "Unknown";

            string theme_info = "%s%s\nIcons: %s".printf(
                theme_name,
                prefer_dark ? " (Dark variant)" : "",
                icon_theme
            );

            info_label.set_text(theme_info);
        }

        private void save_settings() {
            // Apply theme change
            apply_theme_change();

            // Save all settings to config file
            save_config_file();

            debug("Saving preferences...");
            debug("Auto refresh: %s", auto_refresh_switch.get_active().to_string());
            debug("Refresh interval: %.0f seconds", refresh_interval_spin.get_value());
            debug("Auto connect: %s", auto_connect_switch.get_active().to_string());
            debug("Dark mode: %s", current_dark_mode.to_string());
            debug("Show notifications: %s", show_notifications_switch.get_active().to_string());
            debug("Connection timeout: %.0f seconds", connection_timeout_spin.get_value());
            debug("Default username: %s", default_username_entry.get_text());
            debug("Default port: %.0f", default_port_spin.get_value());
            debug("Enable debug: %s", enable_debug_switch.get_active().to_string());
            debug("Auto scroll debug: %s", auto_scroll_debug_switch.get_active().to_string());
        }

        private void cancel_settings() {
            // Revert theme to original state
            updating_theme = true;
            gtk_settings.gtk_application_prefer_dark_theme = original_dark_mode;
            dark_mode_switch.set_active(original_dark_mode);
            current_dark_mode = original_dark_mode;
            updating_theme = false;

            debug("Theme reverted to original: %s", original_dark_mode ? "dark" : "light");
        }

        private string get_config_file_path() {
            string config_dir = Environment.get_user_config_dir();
            string app_config_dir = Path.build_filename(config_dir, "sysmedic-ui");

            // Create config directory if it doesn't exist
            try {
                DirUtils.create_with_parents(app_config_dir, 0755);
            } catch (Error e) {
                debug("Failed to create config directory: %s", e.message);
            }

            return Path.build_filename(app_config_dir, "preferences.conf");
        }

        private void save_config_file() {
            try {
                string config_path = get_config_file_path();
                var key_file = new KeyFile();

                // Theme settings
                key_file.set_boolean("theme", "dark_mode", current_dark_mode);

                // General settings
                key_file.set_boolean("general", "auto_refresh", auto_refresh_switch.get_active());
                key_file.set_integer("general", "refresh_interval", (int)refresh_interval_spin.get_value());
                key_file.set_boolean("general", "show_notifications", show_notifications_switch.get_active());

                // Connection settings
                key_file.set_boolean("connection", "auto_connect", auto_connect_switch.get_active());
                key_file.set_integer("connection", "timeout", (int)connection_timeout_spin.get_value());
                key_file.set_string("connection", "default_username", default_username_entry.get_text());
                key_file.set_integer("connection", "default_port", (int)default_port_spin.get_value());

                // Debug settings
                key_file.set_boolean("debug", "enable_debug", enable_debug_switch.get_active());
                key_file.set_boolean("debug", "auto_scroll", auto_scroll_debug_switch.get_active());

                // Save to file
                key_file.save_to_file(config_path);
                debug("Settings saved to: %s", config_path);

            } catch (Error e) {
                debug("Failed to save config file: %s", e.message);
            }
        }

        private void load_config_file() {
            try {
                string config_path = get_config_file_path();
                var key_file = new KeyFile();

                if (!key_file.load_from_file(config_path, KeyFileFlags.NONE)) {
                    debug("Config file not found, using defaults");
                    return;
                }

                // Load theme settings
                if (key_file.has_key("theme", "dark_mode")) {
                    bool saved_dark_mode = key_file.get_boolean("theme", "dark_mode");
                    gtk_settings.gtk_application_prefer_dark_theme = saved_dark_mode;
                }

                // Load other settings
                if (key_file.has_key("general", "auto_refresh")) {
                    auto_refresh_switch.set_active(key_file.get_boolean("general", "auto_refresh"));
                }
                if (key_file.has_key("general", "refresh_interval")) {
                    refresh_interval_spin.set_value(key_file.get_integer("general", "refresh_interval"));
                }
                if (key_file.has_key("general", "show_notifications")) {
                    show_notifications_switch.set_active(key_file.get_boolean("general", "show_notifications"));
                }

                if (key_file.has_key("connection", "auto_connect")) {
                    auto_connect_switch.set_active(key_file.get_boolean("connection", "auto_connect"));
                }
                if (key_file.has_key("connection", "timeout")) {
                    connection_timeout_spin.set_value(key_file.get_integer("connection", "timeout"));
                }
                if (key_file.has_key("connection", "default_username")) {
                    default_username_entry.set_text(key_file.get_string("connection", "default_username"));
                }
                if (key_file.has_key("connection", "default_port")) {
                    default_port_spin.set_value(key_file.get_integer("connection", "default_port"));
                }

                if (key_file.has_key("debug", "enable_debug")) {
                    enable_debug_switch.set_active(key_file.get_boolean("debug", "enable_debug"));
                }
                if (key_file.has_key("debug", "auto_scroll")) {
                    auto_scroll_debug_switch.set_active(key_file.get_boolean("debug", "auto_scroll"));
                }

                debug("Settings loaded from: %s", config_path);

            } catch (Error e) {
                debug("Failed to load config file: %s", e.message);
            }
        }

        public bool get_auto_refresh() {
            return auto_refresh_switch.get_active();
        }

        public int get_refresh_interval() {
            return (int)refresh_interval_spin.get_value();
        }

        public bool get_auto_connect() {
            return auto_connect_switch.get_active();
        }

        public bool get_dark_mode() {
            return dark_mode_switch.get_active();
        }

        public bool get_show_notifications() {
            return show_notifications_switch.get_active();
        }

        public int get_connection_timeout() {
            return (int)connection_timeout_spin.get_value();
        }

        public string get_default_username() {
            return default_username_entry.get_text();
        }

        public int get_default_port() {
            return (int)default_port_spin.get_value();
        }

        public bool get_enable_debug() {
            return enable_debug_switch.get_active();
        }

        public bool get_auto_scroll_debug() {
            return auto_scroll_debug_switch.get_active();
        }
    }
}
