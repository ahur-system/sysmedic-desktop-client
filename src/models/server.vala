using Gee;

namespace SysMedicUI.Models {
    public enum ServerStatus {
        OFFLINE,
        CONNECTING,
        ONLINE,
        ERROR
    }

    public class Server : GLib.Object {
        public string id { get; set; }
        public string name { get; set; }
        public string hostname { get; set; }
        public int port { get; set; default = 8080; }
        public string? username { get; set; }
        public string? password { get; set; }
        public string? api_key { get; set; }
        public ServerStatus status { get; set; default = ServerStatus.OFFLINE; }
        public DateTime? last_seen { get; set; }
        public string? last_error { get; set; }

        // Connection settings
        public int timeout_seconds { get; set; default = 30; }
        public bool use_ssl { get; set; default = false; }

        // Cached data
        public SystemMetrics? current_metrics { get; set; }
        public ArrayList<UserActivity>? current_users { get; set; }
        public int unresolved_alerts { get; set; default = 0; }

        public Server(string name, string hostname) {
            this.id = GLib.Uuid.string_random();
            this.name = name;
            this.hostname = hostname;
            this.current_users = new ArrayList<UserActivity>();
        }

        public Server.from_json(Json.Object json_obj) {
            this.id = json_obj.get_string_member("id");
            this.name = json_obj.get_string_member("name");
            this.hostname = json_obj.get_string_member("hostname");
            this.port = (int)json_obj.get_int_member("port");

            if (json_obj.has_member("username")) {
                this.username = json_obj.get_string_member("username");
            }

            if (json_obj.has_member("api_key")) {
                this.api_key = json_obj.get_string_member("api_key");
            }

            this.timeout_seconds = (int)json_obj.get_int_member_with_default("timeout_seconds", 30);
            this.use_ssl = json_obj.get_boolean_member_with_default("use_ssl", false);

            this.current_users = new ArrayList<UserActivity>();
        }

        public Json.Object to_json() {
            var json_obj = new Json.Object();
            json_obj.set_string_member("id", this.id);
            json_obj.set_string_member("name", this.name);
            json_obj.set_string_member("hostname", this.hostname);
            json_obj.set_int_member("port", this.port);
            json_obj.set_int_member("timeout_seconds", this.timeout_seconds);
            json_obj.set_boolean_member("use_ssl", this.use_ssl);

            if (this.username != null) {
                json_obj.set_string_member("username", this.username);
            }

            if (this.api_key != null) {
                json_obj.set_string_member("api_key", this.api_key);
            }

            return json_obj;
        }

        public string get_base_url() {
            var protocol = use_ssl ? "https" : "http";
            return @"$protocol://$hostname:$port";
        }

        public string get_display_name() {
            return @"$name ($hostname)";
        }

        public string get_status_text() {
            switch (status) {
                case ServerStatus.ONLINE:
                    if (last_seen != null) {
                        var diff = new DateTime.now_local().difference(last_seen) / TimeSpan.SECOND;
                        if (diff < 60) {
                            return "Online";
                        } else if (diff < 3600) {
                            return @"Last seen $(diff/60)m ago";
                        } else {
                            return @"Last seen $(diff/3600)h ago";
                        }
                    }
                    return "Online";

                case ServerStatus.CONNECTING:
                    return "Connecting...";

                case ServerStatus.ERROR:
                    return last_error ?? "Connection error";

                case ServerStatus.OFFLINE:
                default:
                    return "Offline";
            }
        }

        public string get_status_icon_name() {
            switch (status) {
                case ServerStatus.ONLINE:
                    return "server-online";
                case ServerStatus.CONNECTING:
                    return "server-connecting";
                case ServerStatus.ERROR:
                    return "server-error";
                case ServerStatus.OFFLINE:
                default:
                    return "server-offline";
            }
        }

        public bool is_connected() {
            return status == ServerStatus.ONLINE;
        }

        public void update_status(ServerStatus new_status, string? error_message = null) {
            this.status = new_status;
            this.last_error = error_message;

            if (new_status == ServerStatus.ONLINE) {
                this.last_seen = new DateTime.now_local();
                this.last_error = null;
            }
        }

        public void update_metrics(SystemMetrics metrics) {
            this.current_metrics = metrics;
            this.last_seen = new DateTime.now_local();
        }

        public void update_users(ArrayList<UserActivity> users) {
            this.current_users = users;
            this.last_seen = new DateTime.now_local();
        }
    }
}
