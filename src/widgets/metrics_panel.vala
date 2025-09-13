using Gtk;
using Gee;

namespace SysMedicUI.Widgets {
    public class MetricsPanel : Gtk.Box {
        private Models.SystemMetrics? current_metrics = null;

        // Main containers
        private Gtk.Box header_box;
        private Gtk.FlowBox metrics_flowbox;
        private Gtk.Stack content_stack;
        private Gtk.Spinner loading_spinner;
        private Gtk.ScrolledWindow scrolled_window;
        private uint update_timeout = 0;
        private bool is_updating = false;
        private uint resize_timeout_id = 0;

        // Header widgets
        private Gtk.Label server_name_label;
        private Gtk.Label os_info_label;
        private Gtk.Label status_label;
        private Gtk.Label daemon_status_label;
        private Gtk.Label last_update_label;

        // Metric cards
        private MetricCard cpu_card;
        private MetricCard memory_card;
        private MetricCard disk_card;
        private MetricCard network_card;
        private MetricCard load_card;
        private MetricCard uptime_card;
        private MetricCard alerts_card;

        // Card ordering
        private ArrayList<MetricCard> card_order;

        public MetricsPanel() {
            Object(orientation: Gtk.Orientation.VERTICAL, spacing: 0);
            get_style_context().add_class("main-panel");

            card_order = new ArrayList<MetricCard>();
            setup_widgets();
            show_loading();
        }

        public void add_compact_info(Gtk.Widget compact_info) {
            pack_start(compact_info, false, false, 0);
            reorder_child(compact_info, 0);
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

            var loading_label = new Gtk.Label("Loading server metrics...");
            loading_label.get_style_context().add_class("dim-label");
            loading_box.pack_start(loading_label, false, false, 0);

            content_stack.add_named(loading_box, "loading");

            // Main content
            var main_content = create_main_content();
            content_stack.add_named(main_content, "content");

            pack_start(content_stack, true, true, 0);
        }

        private Gtk.Widget create_main_content() {
            var main_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);

            // Header section
            header_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
            header_box.set_margin_top(16);
            header_box.set_margin_bottom(16);
            header_box.set_margin_start(16);
            header_box.set_margin_end(16);

            // Server info row
            var server_info_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 12);

            server_name_label = new Gtk.Label("");
            server_name_label.get_style_context().add_class("title");
            server_name_label.set_halign(Gtk.Align.START);
            server_info_box.pack_start(server_name_label, false, false, 0);

            os_info_label = new Gtk.Label("");
            os_info_label.get_style_context().add_class("dim-label");
            os_info_label.set_halign(Gtk.Align.START);
            server_info_box.pack_start(os_info_label, false, false, 0);

            last_update_label = new Gtk.Label("");
            last_update_label.get_style_context().add_class("dim-label");
            last_update_label.set_halign(Gtk.Align.END);
            server_info_box.pack_end(last_update_label, false, false, 0);

            header_box.pack_start(server_info_box, false, false, 0);

            // Status row
            var status_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 16);

            status_label = new Gtk.Label("");
            status_label.get_style_context().add_class("heading");
            status_label.set_halign(Gtk.Align.START);
            status_box.pack_start(status_label, false, false, 0);

            daemon_status_label = new Gtk.Label("");
            daemon_status_label.set_halign(Gtk.Align.START);
            status_box.pack_start(daemon_status_label, false, false, 0);

            header_box.pack_start(status_box, false, false, 0);

            main_box.pack_start(header_box, false, false, 0);

            // Separator
            var separator = new Gtk.Separator(Gtk.Orientation.HORIZONTAL);
            main_box.pack_start(separator, false, false, 0);

            // Metrics flowbox for responsive layout
            metrics_flowbox = new Gtk.FlowBox();
            metrics_flowbox.set_valign(Gtk.Align.START);
            metrics_flowbox.set_max_children_per_line(6);
            metrics_flowbox.set_min_children_per_line(1);
            metrics_flowbox.set_row_spacing(12);
            metrics_flowbox.set_column_spacing(12);
            metrics_flowbox.set_margin_top(16);
            metrics_flowbox.set_margin_bottom(16);
            metrics_flowbox.set_margin_start(16);
            metrics_flowbox.set_margin_end(16);
            metrics_flowbox.set_selection_mode(Gtk.SelectionMode.NONE);
            metrics_flowbox.set_homogeneous(true);
            metrics_flowbox.get_style_context().add_class("metrics-flowbox");

            // Create metric cards
            cpu_card = new MetricCard("CPU Usage", "processor-symbolic", "%", this);
            memory_card = new MetricCard("Memory Usage", "memory-symbolic", "%", this);
            disk_card = new MetricCard("Disk Usage", "drive-harddisk-system-symbolic", "%", this);
            network_card = new MetricCard("Network", "network-wired-symbolic", "MB/s", this);
            load_card = new MetricCard("Load Average", "system-run-symbolic", "", this);
            uptime_card = new MetricCard("Uptime", "appointment-soon-symbolic", "", this);
            alerts_card = new MetricCard("Alerts", "dialog-warning-symbolic", "", this);

            // Add cards to flowbox and card order list
            var cards = new MetricCard[] { cpu_card, memory_card, disk_card, network_card, load_card, uptime_card, alerts_card };
            foreach (var card in cards) {
                metrics_flowbox.add(card);
                card_order.add(card);
            }

            scrolled_window = new Gtk.ScrolledWindow(null, null);
            scrolled_window.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
            scrolled_window.add(metrics_flowbox);

            // Connect to size allocation to update flowbox layout
            scrolled_window.size_allocate.connect(on_size_allocate);

            main_box.pack_start(scrolled_window, true, true, 0);

            return main_box;
        }

        private void on_size_allocate(Gtk.Allocation allocation) {
            // Throttle resize updates to avoid excessive recalculation
            if (resize_timeout_id > 0) {
                Source.remove(resize_timeout_id);
            }

            resize_timeout_id = Timeout.add(50, () => {
                update_flowbox_layout(allocation.width);
                resize_timeout_id = 0;
                return false;
            });
        }

        private void update_flowbox_layout(int available_width) {
            // Account for margins and scrollbar
            int usable_width = available_width - 40;
            int card_min_width = 160;
            int spacing = 12;

            if (usable_width < 300) {
                // Very narrow - force single column
                metrics_flowbox.set_max_children_per_line(1);
            } else if (usable_width < 500) {
                // Narrow - prefer 2 columns
                metrics_flowbox.set_max_children_per_line(2);
            } else {
                // Calculate optimal columns based on available space
                int max_per_line = (usable_width + spacing) / (card_min_width + spacing);
                max_per_line = int.max(2, int.min(6, max_per_line));
                metrics_flowbox.set_max_children_per_line((uint)max_per_line);
            }
        }

        public void update_metrics(Models.SystemMetrics metrics) {
            current_metrics = metrics;

            // Update header info
            server_name_label.set_text(metrics.hostname);

            // Display OS name with SysMedic server version if available
            string os_display = metrics.os_name;
            if (metrics.os_version != null && metrics.os_version.has_prefix("SysMedic ")) {
                // Extract version from "SysMedic X.Y.Z" format
                string version = metrics.os_version.substring(9); // Remove "SysMedic " prefix
                os_display = @"$(metrics.os_name) • <small><i>SysMedic v$(version)</i></small>";
                os_info_label.set_markup(os_display);
            } else {
                os_info_label.set_text(os_display);
            }

            // Update status
            status_label.set_markup(@"<span color='$(metrics.get_status_color())'>$(metrics.get_status_display_text())</span>");

            // Daemon status
            if (metrics.daemon_running) {
                daemon_status_label.set_markup("<span color='#27ae60'>● Daemon Running</span>");
            } else {
                daemon_status_label.set_markup("<span color='#e74c3c'>● Daemon Stopped</span>");
            }

            // Last update
            var now = new DateTime.now_local();
            var diff = now.difference(metrics.timestamp) / TimeSpan.SECOND;
            if (diff < 60) {
                last_update_label.set_text("Updated just now");
            } else if (diff < 3600) {
                last_update_label.set_text(@"Updated $(diff/60)m ago");
            } else {
                last_update_label.set_text(@"Updated $(diff/3600)h ago");
            }

            // Update metric cards
            cpu_card.update_value(
                "%.1f".printf(metrics.cpu_percent),
                metrics.cpu_over_threshold ? MetricStatus.CRITICAL : (metrics.cpu_percent > 60 ? MetricStatus.WARNING : MetricStatus.NORMAL),
                @"Threshold: $("%.0f".printf(metrics.cpu_threshold))%"
            );

            memory_card.update_value(
                "%.1f".printf(metrics.memory_percent),
                metrics.memory_over_threshold ? MetricStatus.CRITICAL : (metrics.memory_percent > 60 ? MetricStatus.WARNING : MetricStatus.NORMAL),
                @"$(metrics.format_memory_bytes(metrics.memory_used)) / $(metrics.format_memory_bytes(metrics.memory_total))"
            );

            disk_card.update_value(
                "%.1f".printf(metrics.disk_percent),
                metrics.disk_over_threshold ? MetricStatus.CRITICAL : (metrics.disk_percent > 80 ? MetricStatus.WARNING : MetricStatus.NORMAL),
                @"$(metrics.format_disk_bytes(metrics.disk_used)) / $(metrics.format_disk_bytes(metrics.disk_total))"
            );

            network_card.update_value(
                "%.1f".printf(metrics.network_mbps),
                MetricStatus.NORMAL,
                @"Sent: $(metrics.format_memory_bytes(metrics.network_bytes_sent))\nReceived: $(metrics.format_memory_bytes(metrics.network_bytes_recv))"
            );

            load_card.update_value(
                metrics.get_load_average_text(),
                metrics.load_1min > 2.0 ? MetricStatus.WARNING : MetricStatus.NORMAL,
                @"Processes: $(metrics.total_processes)\nUsers: $(metrics.active_users)"
            );

            uptime_card.update_value(
                metrics.format_uptime(),
                MetricStatus.NORMAL,
                ""
            );

            alerts_card.update_value(
                metrics.unresolved_alerts.to_string(),
                metrics.unresolved_alerts > 0 ? MetricStatus.CRITICAL : MetricStatus.NORMAL,
                metrics.unresolved_alerts > 0 ? "Requires attention" : "All clear"
            );

            // Show content
            content_stack.set_visible_child_name("content");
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
            // TODO: Implement error display
            var error_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 12);
            error_box.set_halign(Gtk.Align.CENTER);
            error_box.set_valign(Gtk.Align.CENTER);

            var error_icon = new Gtk.Image.from_icon_name("dialog-error-symbolic", Gtk.IconSize.DIALOG);
            error_box.pack_start(error_icon, false, false, 0);

            var error_label = new Gtk.Label("Failed to load metrics");
            error_label.get_style_context().add_class("title");
            error_box.pack_start(error_label, false, false, 0);

            var details_label = new Gtk.Label(error_message);
            details_label.get_style_context().add_class("dim-label");
            details_label.set_line_wrap(true);
            details_label.set_max_width_chars(50);
            error_box.pack_start(details_label, false, false, 0);

            content_stack.add_named(error_box, "error");

            // Cancel any pending updates
            if (update_timeout != 0) {
                Source.remove(update_timeout);
                update_timeout = 0;
            }

            if (!is_updating) {
                content_stack.set_visible_child_name("error");
            }
        }

        public void reorder_cards(string source_title, string target_title) {
            MetricCard? source_card = null;
            MetricCard? target_card = null;
            int source_index = -1;
            int target_index = -1;

            // Find source and target cards
            for (int i = 0; i < card_order.size; i++) {
                var card = card_order[i];
                if (card.title == source_title) {
                    source_card = card;
                    source_index = i;
                } else if (card.title == target_title) {
                    target_card = card;
                    target_index = i;
                }
            }

            if (source_card != null && target_card != null && source_index != target_index) {
                // Remove and reinsert in new position
                card_order.remove_at(source_index);

                // Adjust target index if source was before target
                if (source_index < target_index) {
                    target_index--;
                }

                card_order.insert(target_index, source_card);

                // Refresh the flowbox
                refresh_card_order();
            }
        }

        public void refresh_card_order() {
            // Extract cards from their FlowBoxChild containers
            var extracted_cards = new ArrayList<MetricCard>();
            var children = metrics_flowbox.get_children();

            foreach (var child in children) {
                var flowbox_child = child as Gtk.FlowBoxChild;
                if (flowbox_child != null) {
                    var card_widget = flowbox_child.get_child() as MetricCard;
                    if (card_widget != null) {
                        flowbox_child.remove(card_widget);
                        extracted_cards.add(card_widget);
                    }
                    metrics_flowbox.remove(flowbox_child);
                }
            }

            // Re-add cards in new order
            foreach (var card in card_order) {
                metrics_flowbox.add(card);
            }

            metrics_flowbox.show_all();
        }
    }

    public enum MetricStatus {
        NORMAL,
        WARNING,
        CRITICAL
    }

    private class MetricCard : Gtk.EventBox {
        public string title;
        private string icon_name;
        private string unit;

        private Gtk.Image icon;
        private Gtk.Label title_label;
        private Gtk.Label value_label;
        private Gtk.Label subtitle_label;
        private Gtk.Box content_box;
        private weak MetricsPanel parent_panel;

        // Drag and drop state
        private bool is_dragging = false;
        private double drag_start_x = 0;
        private double drag_start_y = 0;

        public MetricCard(string title, string icon_name, string unit, MetricsPanel panel) {
            this.title = title;
            this.icon_name = icon_name;
            this.unit = unit;
            this.parent_panel = panel;

            setup_widgets();
            setup_drag_and_drop();
        }

        private void setup_widgets() {
            get_style_context().add_class("metric-card");
            set_size_request(160, 120);
            set_halign(Gtk.Align.FILL);
            set_valign(Gtk.Align.START);
            set_hexpand(true);
            set_vexpand(false);

            // Create main content box
            content_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 6);

            // Add proper padding to content
            content_box.set_margin_start(12);
            content_box.set_margin_end(12);
            content_box.set_margin_top(12);
            content_box.set_margin_bottom(12);

            // Header with icon and title
            var header_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
            header_box.set_halign(Gtk.Align.START);

            // Make icon bigger (changed from BUTTON to DND which is larger)
            icon = new Gtk.Image.from_icon_name(icon_name, Gtk.IconSize.DND);
            icon.set_pixel_size(32); // Explicitly set larger size
            icon.get_style_context().add_class("dim-label");
            header_box.pack_start(icon, false, false, 0);

            title_label = new Gtk.Label(title);
            title_label.get_style_context().add_class("dim-label");
            title_label.set_halign(Gtk.Align.START);
            header_box.pack_start(title_label, false, false, 0);

            content_box.pack_start(header_box, false, false, 0);

            // Value
            value_label = new Gtk.Label("--");
            value_label.get_style_context().add_class("title");
            value_label.set_halign(Gtk.Align.START);
            content_box.pack_start(value_label, false, false, 0);

            // Subtitle/details
            subtitle_label = new Gtk.Label("");
            subtitle_label.get_style_context().add_class("dim-label");
            subtitle_label.set_halign(Gtk.Align.START);
            subtitle_label.set_line_wrap(true);
            subtitle_label.set_max_width_chars(30);
            content_box.pack_start(subtitle_label, true, true, 0);

            add(content_box);
        }

        private void setup_drag_and_drop() {
            // Set up events for drag and drop
            add_events(Gdk.EventMask.BUTTON_PRESS_MASK |
                      Gdk.EventMask.BUTTON_RELEASE_MASK |
                      Gdk.EventMask.BUTTON_MOTION_MASK |
                      Gdk.EventMask.ENTER_NOTIFY_MASK |
                      Gdk.EventMask.LEAVE_NOTIFY_MASK);

            // Set up drag source
            var targets = new Gtk.TargetEntry[1];
            targets[0] = {"text/plain", 0, 0};
            Gtk.drag_source_set(this, Gdk.ModifierType.BUTTON1_MASK, targets, Gdk.DragAction.MOVE);

            // Set up drag destination
            Gtk.drag_dest_set(this, Gtk.DestDefaults.ALL, targets, Gdk.DragAction.MOVE);

            // Connect drag and drop signals
            drag_begin.connect(on_drag_begin);
            drag_data_get.connect(on_drag_data_get);
            drag_data_received.connect(on_drag_data_received);
            drag_end.connect(on_drag_end);

            // Connect mouse events for visual feedback
            enter_notify_event.connect(on_enter_notify);
            leave_notify_event.connect(on_leave_notify);
            button_press_event.connect(on_button_press);
        }

        private void on_drag_begin(Gdk.DragContext context) {
            is_dragging = true;

            // Create drag icon from the card
            var surface = new Cairo.ImageSurface(Cairo.Format.ARGB32, get_allocated_width(), get_allocated_height());
            var cr = new Cairo.Context(surface);
            draw(cr);

            // Make it slightly transparent
            cr.set_operator(Cairo.Operator.DEST_IN);
            cr.set_source_rgba(1, 1, 1, 0.8);
            cr.paint();

            Gtk.drag_set_icon_surface(context, surface);

            // Add dragging visual state
            get_style_context().add_class("dragging");
        }

        private void on_drag_data_get(Gdk.DragContext context, Gtk.SelectionData selection_data, uint info, uint time) {
            selection_data.set_text(title, -1);
        }

        private void on_drag_data_received(Gdk.DragContext context, int x, int y, Gtk.SelectionData selection_data, uint info, uint time) {
            string? received_data = selection_data.get_text();
            bool success = false;
            if (received_data != null && received_data != title && parent_panel != null) {
                parent_panel.reorder_cards(received_data, title);
                success = true;
            }
            Gtk.drag_finish(context, success, false, time);
        }

        private void on_drag_end(Gdk.DragContext context) {
            is_dragging = false;
            get_style_context().remove_class("dragging");
        }

        private bool on_enter_notify(Gdk.EventCrossing event) {
            if (!is_dragging) {
                get_style_context().add_class("hover");
            }
            return false;
        }

        private bool on_leave_notify(Gdk.EventCrossing event) {
            get_style_context().remove_class("hover");
            return false;
        }

        private bool on_button_press(Gdk.EventButton event) {
            if (event.type == Gdk.EventType.DOUBLE_BUTTON_PRESS && event.button == 1) {
                show_detail_window();
                return true;
            }
            return false;
        }

        private void show_detail_window() {
            var detail_window = new Gtk.Window();
            detail_window.set_title(@"$title Details");
            detail_window.set_default_size(600, 400);
            detail_window.set_modal(true);
            detail_window.set_transient_for(parent_panel.get_toplevel() as Gtk.Window);
            detail_window.set_type_hint(Gdk.WindowTypeHint.DIALOG);

            var content = new Gtk.Box(Gtk.Orientation.VERTICAL, 12);
            content.set_margin_start(24);
            content.set_margin_end(24);
            content.set_margin_top(24);
            content.set_margin_bottom(24);

            // Header
            var header = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 12);
            var large_icon = new Gtk.Image.from_icon_name(icon_name, Gtk.IconSize.DIALOG);
            large_icon.set_pixel_size(64);
            header.pack_start(large_icon, false, false, 0);

            var title_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 4);
            var title_label = new Gtk.Label(@"<span size='x-large' weight='bold'>$title</span>");
            title_label.set_use_markup(true);
            title_label.set_halign(Gtk.Align.START);
            title_box.pack_start(title_label, false, false, 0);

            var current_value = new Gtk.Label(value_label.get_text());
            current_value.get_style_context().add_class("title");
            current_value.set_halign(Gtk.Align.START);
            title_box.pack_start(current_value, false, false, 0);

            header.pack_start(title_box, true, true, 0);
            content.pack_start(header, false, false, 0);

            // Details section
            var details_frame = new Gtk.Frame("Details");
            var details_box = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
            details_box.set_margin_start(12);
            details_box.set_margin_end(12);
            details_box.set_margin_top(12);
            details_box.set_margin_bottom(12);

            var subtitle_text = subtitle_label.get_text();
            if (subtitle_text.length > 0) {
                var details_label = new Gtk.Label(subtitle_text);
                details_label.set_line_wrap(true);
                details_label.set_halign(Gtk.Align.START);
                details_box.pack_start(details_label, false, false, 0);
            }

            // Add metric-specific information
            add_metric_specific_details(details_box);

            details_frame.add(details_box);
            content.pack_start(details_frame, true, true, 0);

            // Close button
            var button_box = new Gtk.ButtonBox(Gtk.Orientation.HORIZONTAL);
            button_box.set_layout(Gtk.ButtonBoxStyle.END);
            var close_button = new Gtk.Button.with_label("Close");
            close_button.clicked.connect(() => detail_window.destroy());
            button_box.pack_start(close_button, false, false, 0);
            content.pack_end(button_box, false, false, 0);

            detail_window.add(content);
            detail_window.show_all();
        }

        private void add_metric_specific_details(Gtk.Box details_box) {
            switch (title) {
                case "CPU Usage":
                    add_detail_row(details_box, "Metric Type:", "System CPU utilization");
                    add_detail_row(details_box, "Unit:", "Percentage");
                    add_detail_row(details_box, "Update Interval:", "Real-time");
                    break;
                case "Memory Usage":
                    add_detail_row(details_box, "Metric Type:", "RAM utilization");
                    add_detail_row(details_box, "Unit:", "Percentage");
                    add_detail_row(details_box, "Includes:", "Used, cached, and buffered memory");
                    break;
                case "Disk Usage":
                    add_detail_row(details_box, "Metric Type:", "Storage utilization");
                    add_detail_row(details_box, "Unit:", "Percentage");
                    add_detail_row(details_box, "Scope:", "Primary filesystem");
                    break;
                case "Network":
                    add_detail_row(details_box, "Metric Type:", "Network throughput");
                    add_detail_row(details_box, "Unit:", "Megabytes per second");
                    add_detail_row(details_box, "Direction:", "Combined sent/received");
                    break;
                case "Load Average":
                    add_detail_row(details_box, "Metric Type:", "System load");
                    add_detail_row(details_box, "Time Periods:", "1, 5, and 15 minutes");
                    add_detail_row(details_box, "Interpretation:", "Average CPU queue length");
                    break;
                case "Uptime":
                    add_detail_row(details_box, "Metric Type:", "System uptime");
                    add_detail_row(details_box, "Format:", "Days, hours, minutes");
                    add_detail_row(details_box, "Since:", "Last system boot");
                    break;
                case "Alerts":
                    add_detail_row(details_box, "Metric Type:", "Active system alerts");
                    add_detail_row(details_box, "Status:", "Unresolved issues count");
                    add_detail_row(details_box, "Priority:", "Requires attention");
                    break;
            }
        }

        private void add_detail_row(Gtk.Box parent, string label, string value) {
            var row = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 12);
            var label_widget = new Gtk.Label(label);
            label_widget.get_style_context().add_class("dim-label");
            label_widget.set_halign(Gtk.Align.START);
            label_widget.set_size_request(120, -1);

            var value_widget = new Gtk.Label(value);
            value_widget.set_halign(Gtk.Align.START);
            value_widget.set_line_wrap(true);

            row.pack_start(label_widget, false, false, 0);
            row.pack_start(value_widget, true, true, 0);
            parent.pack_start(row, false, false, 0);
        }

        public void update_value(string value, MetricStatus status, string subtitle = "") {
            // Update value with unit
            if (unit.length > 0 && !value.contains(unit)) {
                value_label.set_text(@"$value $unit");
            } else {
                value_label.set_text(value);
            }

            // Update styling based on status
            value_label.get_style_context().remove_class("metric-normal");
            value_label.get_style_context().remove_class("metric-warning");
            value_label.get_style_context().remove_class("metric-critical");

            switch (status) {
                case MetricStatus.NORMAL:
                    value_label.get_style_context().add_class("metric-normal");
                    break;
                case MetricStatus.WARNING:
                    value_label.get_style_context().add_class("metric-warning");
                    break;
                case MetricStatus.CRITICAL:
                    value_label.get_style_context().add_class("metric-critical");
                    break;
            }

            // Update subtitle
            subtitle_label.set_text(subtitle);
            subtitle_label.set_visible(subtitle.length > 0);
        }
    }
}
