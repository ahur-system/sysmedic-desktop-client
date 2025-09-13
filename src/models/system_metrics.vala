using Gee;

namespace SysMedicUI.Models {
    public enum SystemStatus {
        LIGHT,
        MEDIUM,
        HEAVY
    }

    public class SystemMetrics : GLib.Object {
        // Basic system info
        public string hostname { get; set; }
        public string os_name { get; set; }
        public string os_version { get; set; }
        public DateTime timestamp { get; set; }

        // CPU metrics
        public double cpu_percent { get; set; }
        public double cpu_threshold { get; set; default = 80.0; }
        public bool cpu_over_threshold { get; set; }

        // Memory metrics
        public double memory_percent { get; set; }
        public double memory_threshold { get; set; default = 80.0; }
        public bool memory_over_threshold { get; set; }
        public uint64 memory_total { get; set; }
        public uint64 memory_used { get; set; }
        public uint64 memory_available { get; set; }

        // Disk metrics
        public double disk_percent { get; set; }
        public double disk_threshold { get; set; default = 85.0; }
        public bool disk_over_threshold { get; set; }
        public uint64 disk_total { get; set; }
        public uint64 disk_used { get; set; }
        public uint64 disk_available { get; set; }

        // Network metrics
        public double network_mbps { get; set; }
        public uint64 network_bytes_sent { get; set; }
        public uint64 network_bytes_recv { get; set; }

        // Load averages
        public double load_1min { get; set; }
        public double load_5min { get; set; }
        public double load_15min { get; set; }

        // System status
        public SystemStatus status { get; set; }
        public bool daemon_running { get; set; }
        public int unresolved_alerts { get; set; }

        // Additional metrics
        public int total_processes { get; set; }
        public int active_users { get; set; }
        public double uptime_hours { get; set; }

        public SystemMetrics() {
            timestamp = new DateTime.now_local();
        }

        public SystemMetrics.from_json(Json.Object json_obj) {
            // Basic info
            this.hostname = json_obj.get_string_member_with_default("hostname", "unknown");
            this.os_name = json_obj.get_string_member_with_default("os_name", "Linux");
            this.os_version = json_obj.get_string_member_with_default("os_version", "Unknown");

            // Parse timestamp
            if (json_obj.has_member("timestamp")) {
                var timestamp_str = json_obj.get_string_member("timestamp");
                this.timestamp = new DateTime.from_iso8601(timestamp_str, null) ?? new DateTime.now_local();
            } else {
                this.timestamp = new DateTime.now_local();
            }

            // CPU metrics
            this.cpu_percent = json_obj.get_double_member_with_default("cpu_percent", 0.0);
            this.cpu_threshold = json_obj.get_double_member_with_default("cpu_threshold", 80.0);
            this.cpu_over_threshold = this.cpu_percent > this.cpu_threshold;

            // Memory metrics
            this.memory_percent = json_obj.get_double_member_with_default("memory_percent", 0.0);
            this.memory_threshold = json_obj.get_double_member_with_default("memory_threshold", 80.0);
            this.memory_over_threshold = this.memory_percent > this.memory_threshold;
            this.memory_total = (uint64)json_obj.get_int_member_with_default("memory_total", 0);
            this.memory_used = (uint64)json_obj.get_int_member_with_default("memory_used", 0);
            this.memory_available = (uint64)json_obj.get_int_member_with_default("memory_available", 0);

            // Disk metrics
            this.disk_percent = json_obj.get_double_member_with_default("disk_percent", 0.0);
            this.disk_threshold = json_obj.get_double_member_with_default("disk_threshold", 85.0);
            this.disk_over_threshold = this.disk_percent > this.disk_threshold;
            this.disk_total = (uint64)json_obj.get_int_member_with_default("disk_total", 0);
            this.disk_used = (uint64)json_obj.get_int_member_with_default("disk_used", 0);
            this.disk_available = (uint64)json_obj.get_int_member_with_default("disk_available", 0);

            // Network metrics
            this.network_mbps = json_obj.get_double_member_with_default("network_mbps", 0.0);
            this.network_bytes_sent = (uint64)json_obj.get_int_member_with_default("network_bytes_sent", 0);
            this.network_bytes_recv = (uint64)json_obj.get_int_member_with_default("network_bytes_recv", 0);

            // Load averages
            this.load_1min = json_obj.get_double_member_with_default("load_1min", 0.0);
            this.load_5min = json_obj.get_double_member_with_default("load_5min", 0.0);
            this.load_15min = json_obj.get_double_member_with_default("load_15min", 0.0);

            // Status
            var status_str = json_obj.get_string_member_with_default("status", "light");
            this.status = parse_status_from_string(status_str);
            this.daemon_running = json_obj.get_boolean_member_with_default("daemon_running", false);
            this.unresolved_alerts = (int)json_obj.get_int_member_with_default("unresolved_alerts", 0);

            // Additional metrics
            this.total_processes = (int)json_obj.get_int_member_with_default("total_processes", 0);
            this.active_users = (int)json_obj.get_int_member_with_default("active_users", 0);
            this.uptime_hours = json_obj.get_double_member_with_default("uptime_hours", 0.0);
        }

        public Json.Object to_json() {
            var json_obj = new Json.Object();

            json_obj.set_string_member("hostname", hostname);
            json_obj.set_string_member("os_name", os_name);
            json_obj.set_string_member("os_version", os_version);
            json_obj.set_string_member("timestamp", timestamp.to_string());

            json_obj.set_double_member("cpu_percent", cpu_percent);
            json_obj.set_double_member("cpu_threshold", cpu_threshold);
            json_obj.set_double_member("memory_percent", memory_percent);
            json_obj.set_double_member("memory_threshold", memory_threshold);
            json_obj.set_int_member("memory_total", (int64)memory_total);
            json_obj.set_int_member("memory_used", (int64)memory_used);
            json_obj.set_int_member("memory_available", (int64)memory_available);

            json_obj.set_double_member("disk_percent", disk_percent);
            json_obj.set_double_member("disk_threshold", disk_threshold);
            json_obj.set_int_member("disk_total", (int64)disk_total);
            json_obj.set_int_member("disk_used", (int64)disk_used);
            json_obj.set_int_member("disk_available", (int64)disk_available);

            json_obj.set_double_member("network_mbps", network_mbps);
            json_obj.set_int_member("network_bytes_sent", (int64)network_bytes_sent);
            json_obj.set_int_member("network_bytes_recv", (int64)network_bytes_recv);

            json_obj.set_double_member("load_1min", load_1min);
            json_obj.set_double_member("load_5min", load_5min);
            json_obj.set_double_member("load_15min", load_15min);

            json_obj.set_string_member("status", status_to_string());
            json_obj.set_boolean_member("daemon_running", daemon_running);
            json_obj.set_int_member("unresolved_alerts", unresolved_alerts);

            json_obj.set_int_member("total_processes", total_processes);
            json_obj.set_int_member("active_users", active_users);
            json_obj.set_double_member("uptime_hours", uptime_hours);

            return json_obj;
        }

        public string status_to_string() {
            switch (status) {
                case SystemStatus.LIGHT:
                    return "light";
                case SystemStatus.MEDIUM:
                    return "medium";
                case SystemStatus.HEAVY:
                    return "heavy";
                default:
                    return "unknown";
            }
        }

        public SystemStatus parse_status_from_string(string status_str) {
            switch (status_str.down()) {
                case "light":
                    return SystemStatus.LIGHT;
                case "medium":
                    return SystemStatus.MEDIUM;
                case "heavy":
                    return SystemStatus.HEAVY;
                default:
                    return SystemStatus.LIGHT;
            }
        }

        public string get_status_display_text() {
            switch (status) {
                case SystemStatus.LIGHT:
                    return "Light Usage";
                case SystemStatus.MEDIUM:
                    return "Medium Usage";
                case SystemStatus.HEAVY:
                    return "Heavy Load";
                default:
                    return "Unknown";
            }
        }

        public string get_status_color() {
            switch (status) {
                case SystemStatus.LIGHT:
                    return "#27ae60"; // Green
                case SystemStatus.MEDIUM:
                    return "#f39c12"; // Orange
                case SystemStatus.HEAVY:
                    return "#e74c3c"; // Red
                default:
                    return "#95a5a6"; // Gray
            }
        }

        public string format_memory_bytes(uint64 bytes) {
            if (bytes >= 1073741824) {
                return "%.1f GB".printf(bytes / 1073741824.0);
            } else if (bytes >= 1048576) {
                return "%.1f MB".printf(bytes / 1048576.0);
            } else if (bytes >= 1024) {
                return "%.1f KB".printf(bytes / 1024.0);
            } else {
                return "%llu B".printf(bytes);
            }
        }

        public string format_uptime() {
            if (uptime_hours >= 24) {
                var days = (int)(uptime_hours / 24);
                var hours = (int)(uptime_hours % 24);
                return "%d days, %d hours".printf(days, hours);
            } else {
                return "%.1f hours".printf(uptime_hours);
            }
        }

        public string format_disk_bytes(uint64 bytes) {
            if (bytes >= 1099511627776) { // 1 TB
                return "%.1f TB".printf(bytes / 1099511627776.0);
            } else if (bytes >= 1073741824) { // 1 GB
                return "%.1f GB".printf(bytes / 1073741824.0);
            } else if (bytes >= 1048576) { // 1 MB
                return "%.1f MB".printf(bytes / 1048576.0);
            } else if (bytes >= 1024) { // 1 KB
                return "%.1f KB".printf(bytes / 1024.0);
            } else {
                return "%llu B".printf(bytes);
            }
        }

        public string get_load_average_text() {
            return "%.2f, %.2f, %.2f".printf(load_1min, load_5min, load_15min);
        }

        public bool has_critical_issues() {
            return cpu_over_threshold || memory_over_threshold || disk_over_threshold || unresolved_alerts > 0;
        }

        public bool is_stale(int max_age_minutes = 5) {
            var now = new DateTime.now_local();
            var age_minutes = now.difference(timestamp) / TimeSpan.MINUTE;
            return age_minutes > max_age_minutes;
        }


    }
}
