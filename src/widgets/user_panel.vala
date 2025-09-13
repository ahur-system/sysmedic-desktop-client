using Gtk;
using Gee;

namespace SysMedicUI.Widgets {
    public class UserPanel : Gtk.Box {
        private ArrayList<Models.UserActivity>? current_users = null;

        // Main containers
        private Gtk.Box header_box;
        private Gtk.ListBox user_list;
        private Gtk.Stack content_stack;
        private Gtk.Spinner loading_spinner;
        private Gtk.SearchEntry search_entry;
        private uint update_timeout = 0;
        private bool is_updating = false;

        // Header widgets
        private Gtk.Label title_label;
        private Gtk.Label count_label;
        private Gtk.Button sort_button;

        // Sorting
        private UserSortMode sort_mode = UserSortMode.CPU_DESC;

        public UserPanel() {
            Object(orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            get_style_context().add_class("main-panel");

            setup_widgets();
            show_loading();
        }

        private void setup_widgets() {
            // Create content stack
            content_stack = new Gtk.Stack();
            content_stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE);
            content_stack.set_transition_duration(150);

            // Loading screen
            var loading_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 12);
            loading_box.set_halign(Gtk.Align.CENTER);
            loading_box.set_valign(Gtk.Align.CENTER);

            loading_spinner = new Gtk.Spinner();
            loading_spinner.set_size_request(32, 32);
            loading_spinner.start();
            loading_box.pack_start(loading_spinner, false, false, 0);

            var loading_label = new Gtk.Label("Loading user activity...");
            loading_label.get_style_context().add_class("dim-label");
            loading_box.pack_start(loading_label, false, false, 0);

            content_stack.add_named(loading_box, "loading");

            // Main content
            var main_content = create_main_content();
            content_stack.add_named(main_content, "content");

            // Empty state
            var empty_box = create_empty_state();
            content_stack.add_named(empty_box, "empty");

            pack_start(content_stack, true, true, 0);
        }

        private Gtk.Widget create_main_content() {
            var main_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);

            // Header section
            header_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
            header_box.set_margin_top(16);
            header_box.set_margin_bottom(8);
            header_box.set_margin_start(16);
            header_box.set_margin_end(16);

            // Title row
            var title_row = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 12);

            title_label = new Gtk.Label("Top Resource Users");
            title_label.get_style_context().add_class("heading");
            title_label.set_halign(Gtk.Align.START);
            title_row.pack_start(title_label, false, false, 0);

            count_label = new Gtk.Label("");
            count_label.get_style_context().add_class("dim-label");
            count_label.set_halign(Gtk.Align.START);
            title_row.pack_start(count_label, false, false, 0);

            // Sort button
            sort_button = new Gtk.Button.with_label("Sort by CPU ▼");
            sort_button.get_style_context().add_class("flat");
            sort_button.set_halign(Gtk.Align.END);
            sort_button.clicked.connect(show_sort_menu);
            title_row.pack_end(sort_button, false, false, 0);

            header_box.pack_start(title_row, false, false, 0);

            // Search entry
            search_entry = new Gtk.SearchEntry();
            search_entry.set_placeholder_text("Search users...");
            search_entry.search_changed.connect(filter_users);
            header_box.pack_start(search_entry, false, false, 0);

            main_box.pack_start(header_box, false, false, 0);

            // Separator
            var separator = new Gtk.Separator(Gtk.Orientation.HORIZONTAL);
            main_box.pack_start(separator, false, false, 0);

            // User list
            user_list = new Gtk.ListBox();
            user_list.set_selection_mode(Gtk.SelectionMode.NONE);
            user_list.get_style_context().add_class("user-list");

            // Custom sorting
            user_list.set_sort_func((row1, row2) => {
                var item1 = (UserListItem)row1;
                var item2 = (UserListItem)row2;
                return compare_users(item1.user, item2.user);
            });

            // Custom filtering
            user_list.set_filter_func((row) => {
                var item = (UserListItem)row;
                var search_text = search_entry.get_text().down();

                if (search_text.length == 0) return true;

                return item.user.username.down().contains(search_text) ||
                       (item.user.full_name != null && item.user.full_name.down().contains(search_text)) ||
                       (item.user.primary_process != null && item.user.primary_process.down().contains(search_text));
            });

            var scrolled = new Gtk.ScrolledWindow(null, null);
            scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
            scrolled.add(user_list);

            main_box.pack_start(scrolled, true, true, 0);

            return main_box;
        }

        private Gtk.Widget create_empty_state() {
            var empty_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 24);
            empty_box.set_halign(Gtk.Align.CENTER);
            empty_box.set_valign(Gtk.Align.CENTER);
            empty_box.set_margin_start(48);
            empty_box.set_margin_end(48);

            var icon = new Gtk.Image.from_icon_name("system-users-symbolic", Gtk.IconSize.DIALOG);
            icon.set_pixel_size(64);
            icon.get_style_context().add_class("dim-label");
            empty_box.pack_start(icon, false, false, 0);

            var title = new Gtk.Label("No User Activity");
            title.get_style_context().add_class("title");
            empty_box.pack_start(title, false, false, 0);

            var description = new Gtk.Label("No user activity data available for this server.");
            description.set_justify(Gtk.Justification.CENTER);
            description.get_style_context().add_class("dim-label");
            empty_box.pack_start(description, false, false, 0);

            return empty_box;
        }

        public void update_users(ArrayList<Models.UserActivity> users) {
            current_users = users;

            // Clear existing items
            user_list.foreach((child) => {
                user_list.remove(child);
            });

            if (users.size == 0) {
                content_stack.set_visible_child_name("empty");
                return;
            }

            // Add user items
            foreach (var user in users) {
                var item = new UserListItem(user);
                user_list.add(item);
                item.show_all();
            }

            // Update header
            update_header();

            // Show content
            content_stack.set_visible_child_name("content");
        }

        private void update_header() {
            if (current_users == null) return;

            count_label.set_text(@"($(current_users.size) users)");

            // Count users with issues
            int users_with_issues = 0;
            int persistent_issues = 0;
            foreach (var user in current_users) {
                if (user.has_issues()) {
                    users_with_issues++;
                }
                if (user.has_persistent_issues()) {
                    persistent_issues++;
                }
            }

            if (persistent_issues > 0) {
                title_label.set_markup("Top Resource Users <span color='#e74c3c'>(%d persistent)</span>".printf(persistent_issues));
            } else if (users_with_issues > 0) {
                title_label.set_markup("Top Resource Users <span color='#f39c12'>(%d with issues)</span>".printf(users_with_issues));
            } else {
                title_label.set_text("Top Resource Users");
            }
        }

        private void show_sort_menu() {
            var menu = new Gtk.Menu();

            var cpu_item = new Gtk.CheckMenuItem.with_label("Sort by CPU Usage");
            cpu_item.set_active(sort_mode == UserSortMode.CPU_DESC);
            cpu_item.activate.connect(() => set_sort_mode(UserSortMode.CPU_DESC));
            menu.append(cpu_item);

            var memory_item = new Gtk.CheckMenuItem.with_label("Sort by Memory Usage");
            memory_item.set_active(sort_mode == UserSortMode.MEMORY_DESC);
            memory_item.activate.connect(() => set_sort_mode(UserSortMode.MEMORY_DESC));
            menu.append(memory_item);

            var processes_item = new Gtk.CheckMenuItem.with_label("Sort by Process Count");
            processes_item.set_active(sort_mode == UserSortMode.PROCESSES_DESC);
            processes_item.activate.connect(() => set_sort_mode(UserSortMode.PROCESSES_DESC));
            menu.append(processes_item);

            var name_item = new Gtk.CheckMenuItem.with_label("Sort by Username");
            name_item.set_active(sort_mode == UserSortMode.NAME_ASC);
            name_item.activate.connect(() => set_sort_mode(UserSortMode.NAME_ASC));
            menu.append(name_item);

            menu.show_all();
            menu.popup_at_widget(sort_button, Gdk.Gravity.SOUTH_WEST, Gdk.Gravity.NORTH_WEST, null);
        }

        private void set_sort_mode(UserSortMode mode) {
            sort_mode = mode;

            string label;
            switch (mode) {
                case UserSortMode.CPU_DESC:
                    label = "Sort by CPU ▼";
                    break;
                case UserSortMode.MEMORY_DESC:
                    label = "Sort by Memory ▼";
                    break;
                case UserSortMode.PROCESSES_DESC:
                    label = "Sort by Processes ▼";
                    break;
                case UserSortMode.NAME_ASC:
                    label = "Sort by Name ▲";
                    break;
                default:
                    label = "Sort";
                    break;
            }

            sort_button.set_label(label);
            user_list.invalidate_sort();
        }

        private int compare_users(Models.UserActivity user1, Models.UserActivity user2) {
            switch (sort_mode) {
                case UserSortMode.CPU_DESC:
                    if (user1.cpu_percent > user2.cpu_percent) return -1;
                    if (user1.cpu_percent < user2.cpu_percent) return 1;
                    break;
                case UserSortMode.MEMORY_DESC:
                    if (user1.memory_percent > user2.memory_percent) return -1;
                    if (user1.memory_percent < user2.memory_percent) return 1;
                    break;
                case UserSortMode.PROCESSES_DESC:
                    if (user1.process_count > user2.process_count) return -1;
                    if (user1.process_count < user2.process_count) return 1;
                    break;
                case UserSortMode.NAME_ASC:
                    return user1.username.collate(user2.username);
            }

            // Fallback to username sorting
            return user1.username.collate(user2.username);
        }

        private void filter_users() {
            user_list.invalidate_filter();
        }

        public void show_loading() {
            // Cancel any pending updates
            if (update_timeout != 0) {
                Source.remove(update_timeout);
                update_timeout = 0;
            }

            if (!is_updating) {
                loading_spinner.start();
                content_stack.set_visible_child_name("loading");
            }
        }

        public void show_error(string error_message) {
            // Cancel any pending updates
            if (update_timeout != 0) {
                Source.remove(update_timeout);
                update_timeout = 0;
            }

            if (!is_updating) {
                // TODO: Implement error display similar to MetricsPanel
                content_stack.set_visible_child_name("empty");
            }
        }
    }

    public enum UserSortMode {
        CPU_DESC,
        MEMORY_DESC,
        PROCESSES_DESC,
        NAME_ASC
    }

    private class UserListItem : Gtk.ListBoxRow {
        public Models.UserActivity user { get; private set; }

        private Gtk.Box main_box;
        private Gtk.Label username_label;
        private Gtk.Label usage_label;
        private Gtk.Label warning_label;
        private Gtk.Label session_label;
        private Gtk.ProgressBar cpu_progress;
        private Gtk.ProgressBar memory_progress;
        private Gtk.Box processes_box;

        public UserListItem(Models.UserActivity user) {
            this.user = user;
            setup_widgets();
            update_display();
        }

        private void setup_widgets() {
            set_margin_top(4);
            set_margin_bottom(4);
            set_margin_start(8);
            set_margin_end(8);

            main_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
            main_box.set_margin_top(12);
            main_box.set_margin_bottom(12);
            main_box.set_margin_start(12);
            main_box.set_margin_end(12);

            // Header row with username and session info
            var header_row = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);

            username_label = new Gtk.Label("");
            username_label.get_style_context().add_class("heading");
            username_label.set_halign(Gtk.Align.START);
            header_row.pack_start(username_label, false, false, 0);

            session_label = new Gtk.Label("");
            session_label.get_style_context().add_class("dim-label");
            session_label.set_halign(Gtk.Align.START);
            header_row.pack_start(session_label, false, false, 0);

            warning_label = new Gtk.Label("");
            warning_label.get_style_context().add_class("persistent-warning");
            warning_label.set_halign(Gtk.Align.END);
            header_row.pack_end(warning_label, false, false, 0);

            main_box.pack_start(header_row, false, false, 0);

            // Usage summary
            usage_label = new Gtk.Label("");
            usage_label.get_style_context().add_class("dim-label");
            usage_label.set_halign(Gtk.Align.START);
            main_box.pack_start(usage_label, false, false, 0);

            // Progress bars
            var progress_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 4);

            // CPU progress
            var cpu_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
            var cpu_label = new Gtk.Label("CPU:");
            cpu_label.set_size_request(60, -1);
            cpu_label.set_halign(Gtk.Align.START);
            cpu_box.pack_start(cpu_label, false, false, 0);

            cpu_progress = new Gtk.ProgressBar();
            cpu_progress.set_show_text(true);
            cpu_box.pack_start(cpu_progress, true, true, 0);

            progress_box.pack_start(cpu_box, false, false, 0);

            // Memory progress
            var memory_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
            var memory_label = new Gtk.Label("Memory:");
            memory_label.set_size_request(60, -1);
            memory_label.set_halign(Gtk.Align.START);
            memory_box.pack_start(memory_label, false, false, 0);

            memory_progress = new Gtk.ProgressBar();
            memory_progress.set_show_text(true);
            memory_box.pack_start(memory_progress, true, true, 0);

            progress_box.pack_start(memory_box, false, false, 0);

            main_box.pack_start(progress_box, false, false, 0);

            // Top processes
            processes_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 2);
            main_box.pack_start(processes_box, false, false, 0);

            add(main_box);
        }

        public void update_display() {
            // Username
            username_label.set_text(user.get_display_name());

            // Session info
            session_label.set_text(user.get_session_info());

            // Usage summary
            usage_label.set_text(user.get_usage_summary());

            // Warning label
            var warning_text = user.get_warning_text();
            if (warning_text.length > 0) {
                warning_label.set_text(warning_text);
                warning_label.show();
            } else {
                warning_label.hide();
            }

            // CPU progress
            cpu_progress.set_fraction(user.cpu_percent / 100.0);
            cpu_progress.set_text(@"$("%.1f".printf(user.cpu_percent))%");

            // Apply styling based on threshold
            cpu_progress.get_style_context().remove_class("metric-warning");
            cpu_progress.get_style_context().remove_class("metric-critical");
            if (user.cpu_over_threshold) {
                cpu_progress.get_style_context().add_class("metric-critical");
            } else if (user.cpu_percent > 60) {
                cpu_progress.get_style_context().add_class("metric-warning");
            }

            // Memory progress
            memory_progress.set_fraction(user.memory_percent / 100.0);
            memory_progress.set_text(@"$("%.1f".printf(user.memory_percent))% ($(user.format_memory_usage()))");

            // Apply styling based on threshold
            memory_progress.get_style_context().remove_class("metric-warning");
            memory_progress.get_style_context().remove_class("metric-critical");
            if (user.memory_over_threshold) {
                memory_progress.get_style_context().add_class("metric-critical");
            } else if (user.memory_percent > 60) {
                memory_progress.get_style_context().add_class("metric-warning");
            }

            // Top processes
            processes_box.foreach((child) => {
                processes_box.remove(child);
            });

            if (user.top_processes != null && user.top_processes.size > 0) {
                var processes_label = new Gtk.Label("Top Processes:");
                processes_label.get_style_context().add_class("dim-label");
                processes_label.set_halign(Gtk.Align.START);
                processes_label.set_margin_top(4);
                processes_box.pack_start(processes_label, false, false, 0);

                int count = 0;
                foreach (var process in user.top_processes) {
                    if (count >= 3) break; // Show max 3 processes

                    var process_label = new Gtk.Label(process.get_display_text());
                    process_label.get_style_context().add_class("dim-label");
                    process_label.set_halign(Gtk.Align.START);
                    process_label.set_margin_start(16);
                    processes_box.pack_start(process_label, false, false, 0);

                    count++;
                }

                if (user.top_processes.size > 3) {
                    var more_label = new Gtk.Label(@"... and $(user.top_processes.size - 3) more");
                    more_label.get_style_context().add_class("dim-label");
                    more_label.set_halign(Gtk.Align.START);
                    more_label.set_margin_start(16);
                    processes_box.pack_start(more_label, false, false, 0);
                }

                processes_box.show_all();
            }

            // Row styling based on user status
            get_style_context().remove_class("user-normal");
            get_style_context().remove_class("user-warning");
            get_style_context().remove_class("user-critical");

            if (user.has_persistent_issues()) {
                get_style_context().add_class("user-critical");
            } else if (user.has_issues()) {
                get_style_context().add_class("user-warning");
            } else {
                get_style_context().add_class("user-normal");
            }
        }
    }
}
