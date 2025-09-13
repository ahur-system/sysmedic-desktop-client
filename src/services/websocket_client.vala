using Soup;
using Json;
using GLib;
using Gee;

namespace SysMedicUI.Services {
    public enum WebSocketState {
        DISCONNECTED,
        CONNECTING,
        CONNECTED,
        ERROR
    }

    public class WebSocketClient : GLib.Object {
        private Soup.Session session;
        private Soup.WebsocketConnection? websocket;
        private Models.Server server;
        private WebSocketState state = WebSocketState.DISCONNECTED;
        private uint reconnect_timeout_id = 0;
        private uint heartbeat_timeout_id = 0;
        private bool should_reconnect = false;  // Default to no auto-reconnect
        private bool permanently_disabled = false;
        private int reconnect_attempts = 0;
        private const int MAX_RECONNECT_ATTEMPTS = 10;
        private const uint RECONNECT_DELAY_MS = 5000;
        private const uint HEARTBEAT_INTERVAL_S = 30;

        // Request tracking
        private HashMap<string, bool> pending_requests;
        private uint request_counter = 0;

        public signal void state_changed(WebSocketState new_state);
        public signal void system_update_received(Models.SystemMetrics metrics);
        public signal void users_update_received(ArrayList<Models.UserActivity> users);
        public signal void processes_update_received(Json.Array processes);
        public signal void network_update_received(Json.Object network_data);
        public signal void disk_update_received(Json.Object disk_data);
        public signal void services_update_received(Json.Array services);
        public signal void logs_update_received(Json.Array logs);
        public signal void alert_received(Json.Object alert_data);
        public signal void welcome_received(Json.Object welcome_data);
        public signal void connection_error(string error_message);

        public WebSocketClient(Models.Server server) {
            this.server = server;
            this.session = new Soup.Session();
            session.timeout = 30;
            session.user_agent = "SysMedic-UI/1.0.0";

            // Initialize request tracking
            this.pending_requests = new HashMap<string, bool>();

            // Disable proxy for WebSocket connections to avoid interference
            session.proxy_resolver = null;

            // Disable SSL certificate verification for testing
            session.ssl_strict = false;
        }

        public async bool connect_websocket(bool enable_auto_reconnect = false) {
            if (state == WebSocketState.CONNECTING || state == WebSocketState.CONNECTED) {
                return state == WebSocketState.CONNECTED;
            }

            set_state(WebSocketState.CONNECTING);
            if (enable_auto_reconnect) {
                should_reconnect = true;
            }
            reconnect_attempts = 0;

            return yield attempt_connection();
        }

        private double parse_uptime_to_hours(string uptime_str) {
            // Simple uptime parsing for formats like "2d 4h 32m"
            double hours = 0.0;

            if (uptime_str == null || uptime_str.length == 0) {
                return 0.0;
            }

            var parts = uptime_str.split(" ");
            foreach (var part in parts) {
                if (part.has_suffix("d")) {
                    var days = double.parse(part.substring(0, part.length - 1));
                    hours += days * 24;
                } else if (part.has_suffix("h")) {
                    hours += double.parse(part.substring(0, part.length - 1));
                } else if (part.has_suffix("m")) {
                    var minutes = double.parse(part.substring(0, part.length - 1));
                    hours += minutes / 60.0;
                }
            }

            return hours;
        }

        private async bool attempt_connection() {
            try {
                // Build WebSocket URL: ws://[hostname]:[port]/ws?secret=[secret]
                var ws_url = @"ws://$(server.hostname):$(server.port)/ws";
                if (server.api_key != null && server.api_key.length > 0) {
                    ws_url += @"?secret=$(server.api_key)";
                }

                debug("Connecting to WebSocket: %s", ws_url);

                var message = new Soup.Message("GET", ws_url);

                // Add custom headers (libsoup handles core WebSocket headers automatically)
                message.request_headers.append("User-Agent", "SysMedic-UI/1.0.0");

                // Add additional headers that might be expected by the server
                message.request_headers.append("Origin", @"http://$(server.hostname):$(server.port)");
                message.request_headers.append("Host", @"$(server.hostname):$(server.port)");

                // Let libsoup handle the WebSocket handshake headers automatically
                // Setting them manually can cause conflicts with the WebSocket protocol

                debug("WebSocket headers: User-Agent=%s, Origin=%s, Host=%s",
                      message.request_headers.get_one("User-Agent"),
                      message.request_headers.get_one("Origin"),
                      message.request_headers.get_one("Host"));

                // Set up WebSocket connection
                websocket = yield session.websocket_connect_async(
                    message,
                    null,
                    null,
                    null
                );

                if (websocket != null) {
                    setup_websocket_handlers();
                    set_state(WebSocketState.CONNECTED);
                    reconnect_attempts = 0;
                    start_heartbeat();

                    debug("WebSocket connected successfully to %s", server.hostname);
                    return true;
                } else {
                    throw new IOError.FAILED("Failed to establish WebSocket connection");
                }

            } catch (Error e) {
                warning("WebSocket connection failed for %s: %s", server.hostname, e.message);
                debug("Detailed error info - Error domain: %s, Error code: %d",
                      e.domain.to_string(), e.code);
                set_state(WebSocketState.ERROR);
                connection_error(e.message);

                // Only schedule reconnect if explicitly enabled
                if (should_reconnect) {
                    schedule_reconnect();
                }
                return false;
            }
        }

        private void setup_websocket_handlers() {
            if (websocket == null) return;

            websocket.message.connect(on_message_received);
            websocket.error.connect(on_websocket_error);
            websocket.closed.connect(on_websocket_closed);
        }

        private void on_message_received(int type, Bytes message) {
            if (type != Soup.WebsocketDataType.TEXT) {
                return;
            }

            try {
                var message_text = (string)message.get_data();
                debug("WebSocket message received: %s", message_text);

                var parser = new Json.Parser();
                parser.load_from_data(message_text);

                var root = parser.get_root();
                if (root.get_node_type() != Json.NodeType.OBJECT) {
                    warning("Invalid WebSocket message format");
                    return;
                }

                var json_obj = root.get_object();
                handle_message(json_obj);

            } catch (Error e) {
                warning("Failed to parse WebSocket message: %s", e.message);
            }
        }

        private void handle_message(Json.Object message) {
            if (!message.has_member("type")) {
                warning("WebSocket message missing 'type' field");
                return;
            }

            var message_type = message.get_string_member("type");
            var data = message.has_member("data") ? message.get_object_member("data") : null;
            var timestamp = message.has_member("timestamp") ? message.get_string_member("timestamp") : null;
            var request_id = message.has_member("request_id") ? message.get_string_member("request_id") : null;

            debug("Handling WebSocket message type: %s", message_type);

            // If this is a response to our request, mark it as completed
            if (request_id != null && pending_requests.has_key(request_id)) {
                pending_requests.unset(request_id);
                debug("Completed request: %s", request_id);
            }

            switch (message_type) {
                case "welcome":
                    handle_welcome_message(data);
                    break;

                case "system_update":
                    handle_system_update(message, timestamp);
                    break;

                case "users_update":
                    handle_users_update(data, timestamp);
                    break;

                case "processes_update":
                    handle_processes_update(data, timestamp);
                    break;

                case "network_update":
                    handle_network_update(data, timestamp);
                    break;

                case "disk_update":
                    handle_disk_update(data, timestamp);
                    break;

                case "services_update":
                    handle_services_update(data, timestamp);
                    break;

                case "logs_update":
                    handle_logs_update(data, timestamp);
                    break;

                case "alert":
                    handle_alert_message(data, timestamp);
                    break;

                case "heartbeat":
                case "pong":
                    // Heartbeat response, connection is alive
                    debug("Heartbeat response received");
                    break;

                case "error":
                    var error_data = message.get_object_member("data");
                    if (error_data != null && error_data.has_member("error")) {
                        string error_msg = error_data.get_string_member("error");
                        warning("WebSocket error from %s: %s", server.hostname, error_msg);
                    }
                    break;

                case "system_info_response":
                    debug("Received system info response for request: %s", request_id ?? "unknown");
                    if (data != null) {
                        handle_system_update(data, timestamp);
                    }
                    break;

                case "alerts_response":
                    debug("Received alerts response for request: %s", request_id ?? "unknown");
                    // Handle alerts response data
                    break;

                case "user_metrics_response":
                    debug("Received user metrics response for request: %s", request_id ?? "unknown");
                    // Handle user metrics response data
                    break;

                case "config_response":
                    debug("Received config response for request: %s", request_id ?? "unknown");
                    // Handle config response data
                    break;

                case "uptime_response":
                    debug("Received uptime response for request: %s", request_id ?? "unknown");
                    // Handle uptime response data
                    break;

                default:
                    debug("Unknown WebSocket message type: %s", message_type);
                    break;
            }
        }

        private void handle_welcome_message(Json.Object? data) {
            if (data == null) return;

            string message = "";
            string version = "";
            string system = "";
            string daemon = "";
            string status = "";

            if (data.has_member("message")) {
                message = data.get_string_member("message");
            }
            if (data.has_member("version")) {
                version = data.get_string_member("version");
            }
            if (data.has_member("system")) {
                system = data.get_string_member("system");
            }
            if (data.has_member("daemon")) {
                daemon = data.get_string_member("daemon");
            }
            if (data.has_member("status")) {
                status = data.get_string_member("status");
            }

            debug("Welcome message: %s (version: %s, system: %s, daemon: %s, status: %s)",
                  message, version, system, daemon, status);
            welcome_received(data);

            // Update server status
            server.update_status(Models.ServerStatus.ONLINE);
        }

        private void handle_system_update(Json.Object? message, string? timestamp) {
            if (message == null) return;

            try {
                // Get existing metrics to preserve welcome message data, or create new if none
                var metrics = server.current_metrics ?? new Models.SystemMetrics();

                // Update timestamp and hostname
                metrics.hostname = server.hostname ?? "unknown";

                // Parse timestamp from message
                if (message.has_member("timestamp")) {
                    var timestamp_value = message.get_int_member("timestamp");
                    metrics.timestamp = new DateTime.from_unix_local(timestamp_value);
                } else {
                    metrics.timestamp = new DateTime.now_local();
                }

                // Parse alerts
                if (message.has_member("alerts")) {
                    var alerts_member = message.get_member("alerts");
                    if (alerts_member.get_node_type() == Json.NodeType.NULL) {
                        metrics.unresolved_alerts = 0;
                    } else if (alerts_member.get_node_type() == Json.NodeType.ARRAY) {
                        var alerts_array = message.get_array_member("alerts");
                        metrics.unresolved_alerts = (int)alerts_array.get_length();
                    }
                }

                // Parse data object
                var data = message.has_member("data") ? message.get_object_member("data") : null;
                if (data != null) {
                    if (data.has_member("cpu_usage")) {
                        metrics.cpu_percent = data.get_double_member("cpu_usage");
                    }
                    if (data.has_member("memory_usage")) {
                        metrics.memory_percent = data.get_double_member("memory_usage");
                    }
                    if (data.has_member("disk_usage")) {
                        metrics.disk_percent = data.get_double_member("disk_usage");
                        metrics.disk_over_threshold = metrics.disk_percent > metrics.disk_threshold;
                    }
                    if (data.has_member("uptime")) {
                        var uptime_str = data.get_string_member("uptime");
                        if (uptime_str != null) {
                            metrics.uptime_hours = parse_uptime_to_hours(uptime_str);
                        }
                    }
                    if (data.has_member("summary")) {
                        // Summary contains readable system information - could be logged for debugging
                        var summary = data.get_string_member("summary");
                        debug("System summary: %s", summary);
                    }
                }

                // Parse system object for detailed metrics
                var system = message.has_member("system") ? message.get_object_member("system") : null;
                if (system != null && system.has_member("system")) {
                    var system_metrics = system.get_object_member("system");

                    if (system_metrics.has_member("cpu")) {
                        metrics.cpu_percent = system_metrics.get_double_member("cpu");
                    }
                    if (system_metrics.has_member("memory")) {
                        metrics.memory_percent = system_metrics.get_double_member("memory");
                    }
                    if (system_metrics.has_member("network")) {
                        // This is network usage, store in network_bytes_sent temporarily
                        metrics.network_bytes_sent = (uint64)system_metrics.get_double_member("network");
                    }
                    if (system_metrics.has_member("load1")) {
                        metrics.load_1min = system_metrics.get_double_member("load1");
                    }
                    if (system_metrics.has_member("load5")) {
                        metrics.load_5min = system_metrics.get_double_member("load5");
                    }
                    if (system_metrics.has_member("load15")) {
                        metrics.load_15min = system_metrics.get_double_member("load15");
                    }
                }

                // Parse users
                if (system != null && system.has_member("users")) {
                    var users_member = system.get_member("users");
                    if (users_member.get_node_type() == Json.NodeType.NULL) {
                        metrics.active_users = 0;
                    } else if (users_member.get_node_type() == Json.NodeType.ARRAY) {
                        var users_array = system.get_array_member("users");
                        metrics.active_users = (int)users_array.get_length();
                    }
                }

                // Determine system status based on CPU, memory, and disk usage
                var cpu = metrics.cpu_percent;
                var memory = metrics.memory_percent;
                var disk = metrics.disk_percent;

                if (cpu > 80 || memory > 85 || disk > 90) {
                    metrics.status = Models.SystemStatus.HEAVY;
                } else if (cpu > 60 || memory > 70 || disk > 80) {
                    metrics.status = Models.SystemStatus.MEDIUM;
                } else {
                    metrics.status = Models.SystemStatus.LIGHT;
                }

                // Set daemon running status (assume true if we're receiving updates)
                metrics.daemon_running = true;

                debug("System update: CPU=%.1f%%, Memory=%.1f%%, Disk=%.1f%%, Load=[%.2f, %.2f, %.2f], Users=%d, Alerts=%d",
                      metrics.cpu_percent, metrics.memory_percent, metrics.disk_percent,
                      metrics.load_1min, metrics.load_5min, metrics.load_15min,
                      metrics.active_users, metrics.unresolved_alerts);

                // Update server with new metrics
                server.update_metrics(metrics);
                system_update_received(metrics);

            } catch (Error e) {
                warning("Failed to parse system update: %s", e.message);
            }
        }

        private void handle_users_update(Json.Object? data, string? timestamp) {
            if (data == null) return;

            try {
                var users = new ArrayList<Models.UserActivity>();

                if (data.has_member("users") && data.get_member("users").get_node_type() == Json.NodeType.ARRAY) {
                    var users_array = data.get_array_member("users");
                    users_array.foreach_element((array, index, element) => {
                        try {
                            var user_obj = element.get_object();
                            var user = new Models.UserActivity.from_json(user_obj);
                            users.add(user);
                        } catch (Error e) {
                            warning("Failed to parse user at index %u: %s", index, e.message);
                        }
                    });
                }

                debug("Users update: %d users received", users.size);

                // Update server with new user data
                server.update_users(users);
                users_update_received(users);

            } catch (Error e) {
                warning("Failed to parse users update: %s", e.message);
            }
        }

        private void handle_processes_update(Json.Object? data, string? timestamp) {
            if (data == null) return;

            try {
                if (data.has_member("processes") && data.get_member("processes").get_node_type() == Json.NodeType.ARRAY) {
                    var processes_array = data.get_array_member("processes");
                    debug("Processes update: %u processes received", processes_array.get_length());
                    processes_update_received(processes_array);
                }
            } catch (Error e) {
                warning("Failed to parse processes update: %s", e.message);
            }
        }

        private void handle_network_update(Json.Object? data, string? timestamp) {
            if (data == null) return;

            debug("Network update received");
            network_update_received(data);
        }

        private void handle_disk_update(Json.Object? data, string? timestamp) {
            if (data == null) return;

            debug("Disk update received");
            disk_update_received(data);
        }

        private void handle_services_update(Json.Object? data, string? timestamp) {
            if (data == null) return;

            try {
                if (data.has_member("services") && data.get_member("services").get_node_type() == Json.NodeType.ARRAY) {
                    var services_array = data.get_array_member("services");
                    debug("Services update: %u services received", services_array.get_length());
                    services_update_received(services_array);
                }
            } catch (Error e) {
                warning("Failed to parse services update: %s", e.message);
            }
        }

        private void handle_logs_update(Json.Object? data, string? timestamp) {
            if (data == null) return;

            try {
                if (data.has_member("logs") && data.get_member("logs").get_node_type() == Json.NodeType.ARRAY) {
                    var logs_array = data.get_array_member("logs");
                    debug("Logs update: %u log entries received", logs_array.get_length());
                    logs_update_received(logs_array);
                }
            } catch (Error e) {
                warning("Failed to parse logs update: %s", e.message);
            }
        }

        private void handle_alert_message(Json.Object? data, string? timestamp) {
            if (data == null) return;

            debug("Alert received: %s", Json.to_string(new Json.Node.alloc().init_object(data), false));

            // Update server alert count
            server.unresolved_alerts++;

            alert_received(data);
        }

        private void on_websocket_error(Error error) {
            warning("WebSocket error for %s: %s", server.hostname, error.message);
            set_state(WebSocketState.ERROR);
            connection_error(error.message);

            cleanup_connection();

            if (should_reconnect) {
                schedule_reconnect();
            } else {
                debug("Not scheduling reconnect for %s due to should_reconnect=false", server.hostname);
            }
        }

        private void on_websocket_closed() {
            debug("WebSocket connection closed for %s", server.hostname);
            set_state(WebSocketState.DISCONNECTED);

            cleanup_connection();

            if (should_reconnect) {
                schedule_reconnect();
            }
        }

        private void schedule_reconnect() {
            if (permanently_disabled) {
                debug("Reconnection permanently disabled for %s (manually disconnected)", server.hostname);
                return;
            }

            if (!should_reconnect) {
                debug("Auto-reconnect disabled for %s", server.hostname);
                return;
            }

            if (reconnect_attempts >= MAX_RECONNECT_ATTEMPTS) {
                warning("Max reconnection attempts reached for %s", server.hostname);
                server.update_status(Models.ServerStatus.ERROR, "Max reconnection attempts reached");
                return;
            }

            if (reconnect_timeout_id > 0) {
                Source.remove(reconnect_timeout_id);
            }

            reconnect_attempts++;
            var delay = RECONNECT_DELAY_MS * reconnect_attempts; // Exponential backoff

            debug("Scheduling reconnection attempt %d for %s in %ums",
                  reconnect_attempts, server.hostname, delay);

            reconnect_timeout_id = Timeout.add(delay, () => {
                reconnect_timeout_id = 0;
                if (should_reconnect) {
                    attempt_connection.begin();
                }
                return false;
            });
        }

        private void start_heartbeat() {
            if (heartbeat_timeout_id > 0) {
                Source.remove(heartbeat_timeout_id);
            }

            heartbeat_timeout_id = Timeout.add_seconds(HEARTBEAT_INTERVAL_S, () => {
                if (websocket != null && state == WebSocketState.CONNECTED) {
                    send_heartbeat();
                    return true;
                } else {
                    heartbeat_timeout_id = 0;
                    return false;
                }
            });
        }

        private void send_heartbeat() {
            if (websocket == null || state != WebSocketState.CONNECTED) {
                return;
            }

            try {
                var heartbeat_msg = "{\"type\":\"ping\",\"timestamp\":\"%s\"}".printf(
                    new DateTime.now_utc().format_iso8601()
                );

                websocket.send_text(heartbeat_msg);
                debug("Heartbeat sent to %s", server.hostname);

            } catch (Error e) {
                warning("Failed to send heartbeat to %s: %s", server.hostname, e.message);
            }
        }

        public void send_command(string command, Json.Object? data = null) {
            if (websocket == null || websocket.get_state() != Soup.WebsocketState.OPEN) {
                warning("Cannot send command: WebSocket not connected");
                return;
            }

            try {
                // Generate unique request ID
                request_counter++;
                string request_id = @"req_$(request_counter)_$(get_real_time() / 1000000)";

                var message = new Json.Object();
                message.set_string_member("type", command);
                message.set_string_member("request_id", request_id);

                if (data != null) {
                    message.set_object_member("data", data);
                }

                // Track pending request
                pending_requests.set(request_id, true);

                var json_string = Json.to_string(new Json.Node.alloc().init_object(message), false);
                websocket.send_text(json_string);

                debug("Command sent to %s: %s (ID: %s)", server.hostname, command, request_id);

            } catch (Error e) {
                warning("Failed to send command to %s: %s", server.hostname, e.message);
            }
        }

        public void disconnect_websocket() {
            should_reconnect = false;

            if (reconnect_timeout_id > 0) {
                Source.remove(reconnect_timeout_id);
                reconnect_timeout_id = 0;
            }

            cleanup_connection();
            set_state(WebSocketState.DISCONNECTED);
        }

        public void permanently_disable_reconnect() {
            debug("Permanently disabling reconnection for %s (manual disconnect)", server.hostname);
            permanently_disabled = true;
            should_reconnect = false;

            if (reconnect_timeout_id > 0) {
                Source.remove(reconnect_timeout_id);
                reconnect_timeout_id = 0;
            }

            cleanup_connection();
            set_state(WebSocketState.DISCONNECTED);
        }

        public void enable_reconnect() {
            debug("Re-enabling reconnection for %s", server.hostname);
            permanently_disabled = false;
            should_reconnect = true;
        }

        private void cleanup_connection() {
            if (heartbeat_timeout_id > 0) {
                Source.remove(heartbeat_timeout_id);
                heartbeat_timeout_id = 0;
            }

            if (websocket != null) {
                try {
                    websocket.close(Soup.WebsocketCloseCode.NORMAL, "Disconnecting");
                } catch (Error e) {
                    debug("Error closing WebSocket: %s", e.message);
                }
                websocket = null;
            }
        }

        private void set_state(WebSocketState new_state) {
            if (state != new_state) {
                debug("WebSocket state changed for %s: %s -> %s",
                      server.hostname, state.to_string(), new_state.to_string());
                state = new_state;
                state_changed(new_state);

                // Update server status based on WebSocket state
                switch (new_state) {
                    case WebSocketState.CONNECTING:
                        server.update_status(Models.ServerStatus.CONNECTING);
                        break;
                    case WebSocketState.CONNECTED:
                        server.update_status(Models.ServerStatus.ONLINE);
                        break;
                    case WebSocketState.ERROR:
                    case WebSocketState.DISCONNECTED:
                        server.update_status(Models.ServerStatus.OFFLINE);
                        break;
                }
            }
        }

        public WebSocketState get_state() {
            return state;
        }

        public bool is_connected() {
            return state == WebSocketState.CONNECTED;
        }

        public override void dispose() {
            disconnect_websocket();
            base.dispose();
        }
    }
}
