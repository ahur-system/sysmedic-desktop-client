using Gee;

namespace SysMedicUI.Models {
    public class UserActivity : GLib.Object {
        // Basic user info
        public string username { get; set; }
        public int uid { get; set; }
        public string? full_name { get; set; }
        public DateTime timestamp { get; set; }

        // Resource usage
        public double cpu_percent { get; set; }
        public double memory_percent { get; set; }
        public uint64 memory_bytes { get; set; }
        public int process_count { get; set; }

        // Thresholds (can be user-specific)
        public double cpu_threshold { get; set; default = 80.0; }
        public double memory_threshold { get; set; default = 80.0; }
        public int persistent_time_minutes { get; set; default = 60; }

        // Status flags
        public bool cpu_over_threshold { get; set; }
        public bool memory_over_threshold { get; set; }
        public bool is_persistent { get; set; }
        public int persistent_duration_minutes { get; set; }

        // Network usage (if available)
        public uint64 network_bytes_sent { get; set; }
        public uint64 network_bytes_recv { get; set; }

        // Process details
        public ArrayList<ProcessInfo>? top_processes { get; set; }
        public string? primary_process { get; set; }

        // Session info
        public bool is_logged_in { get; set; }
        public string? session_type { get; set; } // "console", "ssh", "x11", etc.
        public DateTime? login_time { get; set; }

        public UserActivity(string username) {
            this.username = username;
            this.timestamp = new DateTime.now_local();
            this.top_processes = new ArrayList<ProcessInfo>();
        }

        public UserActivity.from_json(Json.Object json_obj) {
            // Basic info
            this.username = json_obj.get_string_member("username");
            this.uid = (int)json_obj.get_int_member_with_default("uid", 0);

            if (json_obj.has_member("full_name")) {
                this.full_name = json_obj.get_string_member("full_name");
            }

            // Parse timestamp
            if (json_obj.has_member("timestamp")) {
                var timestamp_str = json_obj.get_string_member("timestamp");
                this.timestamp = new DateTime.from_iso8601(timestamp_str, null) ?? new DateTime.now_local();
            } else {
                this.timestamp = new DateTime.now_local();
            }

            // Resource usage
            this.cpu_percent = json_obj.get_double_member_with_default("cpu_percent", 0.0);
            this.memory_percent = json_obj.get_double_member_with_default("memory_percent", 0.0);
            this.memory_bytes = (uint64)json_obj.get_int_member_with_default("memory_bytes", 0);
            this.process_count = (int)json_obj.get_int_member_with_default("process_count", 0);

            // Thresholds
            this.cpu_threshold = json_obj.get_double_member_with_default("cpu_threshold", 80.0);
            this.memory_threshold = json_obj.get_double_member_with_default("memory_threshold", 80.0);
            this.persistent_time_minutes = (int)json_obj.get_int_member_with_default("persistent_time_minutes", 60);

            // Status flags
            this.cpu_over_threshold = this.cpu_percent > this.cpu_threshold;
            this.memory_over_threshold = this.memory_percent > this.memory_threshold;
            this.is_persistent = json_obj.get_boolean_member_with_default("is_persistent", false);
            this.persistent_duration_minutes = (int)json_obj.get_int_member_with_default("persistent_duration_minutes", 0);

            // Network usage
            this.network_bytes_sent = (uint64)json_obj.get_int_member_with_default("network_bytes_sent", 0);
            this.network_bytes_recv = (uint64)json_obj.get_int_member_with_default("network_bytes_recv", 0);

            // Process details
            if (json_obj.has_member("primary_process")) {
                this.primary_process = json_obj.get_string_member("primary_process");
            }

            // Session info
            this.is_logged_in = json_obj.get_boolean_member_with_default("is_logged_in", false);

            if (json_obj.has_member("session_type")) {
                this.session_type = json_obj.get_string_member("session_type");
            }

            if (json_obj.has_member("login_time")) {
                var login_time_str = json_obj.get_string_member("login_time");
                this.login_time = new DateTime.from_iso8601(login_time_str, null);
            }

            // Parse top processes if available
            this.top_processes = new ArrayList<ProcessInfo>();
            if (json_obj.has_member("top_processes")) {
                var processes_array = json_obj.get_array_member("top_processes");
                processes_array.foreach_element((array, index, element) => {
                    var proc_obj = element.get_object();
                    var process = new ProcessInfo.from_json(proc_obj);
                    this.top_processes.add(process);
                });
            }
        }

        public Json.Object to_json() {
            var json_obj = new Json.Object();

            json_obj.set_string_member("username", username);
            json_obj.set_int_member("uid", uid);
            json_obj.set_string_member("timestamp", timestamp.to_string());

            if (full_name != null) {
                json_obj.set_string_member("full_name", full_name);
            }

            json_obj.set_double_member("cpu_percent", cpu_percent);
            json_obj.set_double_member("memory_percent", memory_percent);
            json_obj.set_int_member("memory_bytes", (int64)memory_bytes);
            json_obj.set_int_member("process_count", process_count);

            json_obj.set_double_member("cpu_threshold", cpu_threshold);
            json_obj.set_double_member("memory_threshold", memory_threshold);
            json_obj.set_int_member("persistent_time_minutes", persistent_time_minutes);

            json_obj.set_boolean_member("is_persistent", is_persistent);
            json_obj.set_int_member("persistent_duration_minutes", persistent_duration_minutes);

            json_obj.set_int_member("network_bytes_sent", (int64)network_bytes_sent);
            json_obj.set_int_member("network_bytes_recv", (int64)network_bytes_recv);

            if (primary_process != null) {
                json_obj.set_string_member("primary_process", primary_process);
            }

            json_obj.set_boolean_member("is_logged_in", is_logged_in);

            if (session_type != null) {
                json_obj.set_string_member("session_type", session_type);
            }

            if (login_time != null) {
                json_obj.set_string_member("login_time", login_time.to_string());
            }

            // Add top processes
            if (top_processes != null && top_processes.size > 0) {
                var processes_array = new Json.Array();
                foreach (var process in top_processes) {
                    processes_array.add_object_element(process.to_json());
                }
                json_obj.set_array_member("top_processes", processes_array);
            }

            return json_obj;
        }

        public string get_display_name() {
            if (full_name != null && full_name.length > 0) {
                return @"$username ($full_name)";
            }
            return username;
        }

        public string format_memory_usage() {
            return format_memory_bytes(memory_bytes);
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

        public string get_usage_summary() {
            return "CPU: %.1f%%, Memory: %.1f%%, Processes: %d".printf(
                cpu_percent, memory_percent, process_count
            );
        }

        public string get_warning_text() {
            var warnings = new ArrayList<string>();

            if (cpu_over_threshold) {
                if (is_persistent) {
                    warnings.add("⚠️ High CPU %dm".printf(persistent_duration_minutes));
                } else {
                    warnings.add("⚠️ High CPU");
                }
            }

            if (memory_over_threshold) {
                if (is_persistent) {
                    warnings.add("⚠️ High Memory %dm".printf(persistent_duration_minutes));
                } else {
                    warnings.add("⚠️ High Memory");
                }
            }

            return string.joinv(", ", warnings.to_array());
        }

        public bool has_issues() {
            return cpu_over_threshold || memory_over_threshold;
        }

        public bool has_persistent_issues() {
            return is_persistent && (cpu_over_threshold || memory_over_threshold);
        }

        public string get_session_info() {
            if (!is_logged_in) {
                return "Not logged in";
            }

            var info = session_type ?? "Unknown session";
            if (login_time != null) {
                var duration = new DateTime.now_local().difference(login_time) / TimeSpan.HOUR;
                info += " (%.1fh)".printf(duration);
            }
            return info;
        }


    }

    public class ProcessInfo : GLib.Object {
        public int pid { get; set; }
        public string name { get; set; }
        public double cpu_percent { get; set; }
        public double memory_percent { get; set; }
        public uint64 memory_bytes { get; set; }
        public string? command_line { get; set; }
        public DateTime? start_time { get; set; }

        public ProcessInfo(int pid, string name, double cpu_percent, double memory_percent) {
            this.pid = pid;
            this.name = name;
            this.cpu_percent = cpu_percent;
            this.memory_percent = memory_percent;
        }

        public ProcessInfo.from_json(Json.Object json_obj) {
            this.pid = (int)json_obj.get_int_member("pid");
            this.name = json_obj.get_string_member("name");
            this.cpu_percent = json_obj.get_double_member_with_default("cpu_percent", 0.0);
            this.memory_percent = json_obj.get_double_member_with_default("memory_percent", 0.0);
            this.memory_bytes = (uint64)json_obj.get_int_member_with_default("memory_bytes", 0);

            if (json_obj.has_member("command_line")) {
                this.command_line = json_obj.get_string_member("command_line");
            }

            if (json_obj.has_member("start_time")) {
                var start_time_str = json_obj.get_string_member("start_time");
                this.start_time = new DateTime.from_iso8601(start_time_str, null);
            }
        }

        public Json.Object to_json() {
            var json_obj = new Json.Object();
            json_obj.set_int_member("pid", pid);
            json_obj.set_string_member("name", name);
            json_obj.set_double_member("cpu_percent", cpu_percent);
            json_obj.set_double_member("memory_percent", memory_percent);
            json_obj.set_int_member("memory_bytes", (int64)memory_bytes);

            if (command_line != null) {
                json_obj.set_string_member("command_line", command_line);
            }

            if (start_time != null) {
                json_obj.set_string_member("start_time", start_time.to_string());
            }

            return json_obj;
        }

        public string get_display_text() {
            return "%s (PID: %d) - CPU: %.1f%%, Memory: %.1f%%".printf(
                name, pid, cpu_percent, memory_percent
            );
        }
    }
}
