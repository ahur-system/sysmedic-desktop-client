using Gee;
using GLib;

namespace SysMedicUI.Services {
    public class WebSocketManager : GLib.Object {
        private HashMap<string, WebSocketClient> connections;
        private ServerManager server_manager;
        private bool auto_connect_enabled = false;  // Default to manual connections only
        private HashSet<string> manually_disconnected_servers;

        public signal void server_data_updated(Models.Server server, Models.SystemMetrics metrics);
        public signal void server_users_updated(Models.Server server, ArrayList<Models.UserActivity> users);
        public signal void server_processes_updated(Models.Server server, Json.Array processes);
        public signal void server_network_updated(Models.Server server, Json.Object network_data);
        public signal void server_disk_updated(Models.Server server, Json.Object disk_data);
        public signal void server_services_updated(Models.Server server, Json.Array services);
        public signal void server_logs_updated(Models.Server server, Json.Array logs);
        public signal void server_alert_received(Models.Server server, Json.Object alert_data);
        public signal void server_connected(Models.Server server);
        public signal void server_disconnected(Models.Server server);
        public signal void connection_error(Models.Server server, string error_message);
        public signal void server_status_changed(Models.Server server);

        public WebSocketManager(ServerManager server_manager) {
            this.server_manager = server_manager;
            this.connections = new HashMap<string, WebSocketClient>();
            this.manually_disconnected_servers = new HashSet<string>();

            // Listen for server manager events
            server_manager.server_added.connect(on_server_added);
            server_manager.server_removed.connect(on_server_removed);
            server_manager.server_updated.connect(on_server_updated);
            server_manager.current_server_changed.connect(on_current_server_changed);

            // Do not auto-connect on initialization - connections should be manual
            debug("WebSocket manager initialized with auto_connect_enabled=%s", auto_connect_enabled.to_string());
            debug("No automatic connections will be made - user must manually connect");
        }

        private void on_server_added(Models.Server server) {
            // Do not auto-connect when servers are added - manual connection only
            debug("Server added: %s (no auto-connect)", server.name);
        }

        private void on_server_removed(Models.Server server) {
            // Don't mark as manually disconnected when server is being removed
            system_disconnect_from_server(server);
            // Clean up any manual disconnect flag for removed servers
            manually_disconnected_servers.remove(server.id);
        }

        private void on_server_updated(Models.Server server) {
            // If connection details changed, reconnect
            var client = connections.get(server.id);
            // Do not auto-reconnect when server details change - manual connection only
            if (client != null) {
                debug("Server %s updated, disconnecting existing connection (no auto-reconnect)", server.name);
                system_disconnect_from_server(server);
            }
        }

        private void on_current_server_changed(Models.Server? server) {
            // Do NOT auto-connect when server selection changes
            // Connections should only happen when user explicitly requests them
            debug("Current server changed to: %s (no auto-connect on selection)",
                  server != null ? server.name : "null");

            // Simply log the change - no automatic connection attempts
            if (server != null) {
                var client = connections.get(server.id);
                bool is_connected = client != null && client.is_connected();
                debug("Server %s selection: connected=%s, manually_disconnected=%s",
                      server.name, is_connected.to_string(),
                      manually_disconnected_servers.contains(server.id).to_string());
            }
        }

        public async bool connect_to_server(Models.Server server) {
            // Don't connect to manually disconnected servers unless explicitly requested
            if (manually_disconnected_servers.contains(server.id)) {
                debug("Connection blocked: Server %s is manually disconnected", server.name);
                return false;
            }

            // Check if already connected or connecting
            var existing_client = connections.get(server.id);
            if (existing_client != null) {
                if (existing_client.is_connected()) {
                    debug("Server %s already connected", server.name);
                    return true;
                } else if (existing_client.get_state() == WebSocketState.CONNECTING) {
                    debug("Server %s already connecting", server.name);
                    return false;
                }
            }


            // Disconnect existing client if any
            if (existing_client != null) {
                disconnect_from_server(server);
            }

            debug("Connecting to server: %s (ws://%s:%d/ws)", server.name, server.hostname, server.port);

            // Create new WebSocket client
            var client = new WebSocketClient(server);
            connections.set(server.id, client);

            // Connect signals
            setup_client_signals(client, server);

            // Attempt connection
            var success = yield client.connect_websocket(true);
            if (!success) {
                connections.unset(server.id);
                return false;
            }

            debug("Successfully connected to server: %s", server.name);

            // Clear manual disconnect flag if server successfully connects
            if (manually_disconnected_servers.remove(server.id)) {
                debug("Cleared manual disconnect flag for %s (successful connection)", server.name);
            }

            server_connected(server);
            return true;
        }

        public void disconnect_from_server(Models.Server server) {
            var client = connections.get(server.id);
            if (client != null) {
                debug("Manually disconnecting from server: %s (adding to manual disconnect list)", server.name);
                manually_disconnected_servers.add(server.id);
                client.permanently_disable_reconnect();
                connections.unset(server.id);
                server_disconnected(server);
                debug("Server %s added to manual disconnect list. Total manually disconnected: %d",
                      server.name, manually_disconnected_servers.size);

                // Print current manual disconnect list for debugging
                debug("Current manual disconnect list:");
                foreach (var id in manually_disconnected_servers) {
                    var srv = server_manager.get_server_by_id(id);
                    debug("  - %s (%s)", srv != null ? srv.name : "unknown", id);
                }
            }
        }

        private void system_disconnect_from_server(Models.Server server) {
            // Disconnect server without marking as manually disconnected
            var client = connections.get(server.id);
            if (client != null) {
                debug("System disconnecting from server: %s", server.name);
                client.disconnect_websocket();
                connections.unset(server.id);
                server_disconnected(server);
            }
        }

        public void disconnect_all() {
            debug("Disconnecting from all servers");
            var server_ids = connections.keys.to_array();
            int disconnect_count = 0;

            foreach (var server_id in server_ids) {
                var server = server_manager.get_server_by_id(server_id);
                if (server != null) {
                    debug("Disconnecting server via disconnect_all(): %s", server.name);
                    disconnect_from_server(server);
                    disconnect_count++;
                }
            }
            debug("disconnect_all() completed: %d servers disconnected", disconnect_count);
        }

        public bool is_server_connected(Models.Server server) {
            var client = connections.get(server.id);
            bool is_connected = client != null && client.is_connected();
            debug("is_server_connected() for %s (ID: %s): client_exists=%s, is_connected=%s",
                  server.name, server.id, (client != null).to_string(), is_connected.to_string());
            if (client != null) {
                debug("  Client state: %s", client.get_state().to_string());
            }
            return is_connected;
        }

        public WebSocketClient? get_client_for_server(Models.Server server) {
            return connections.get(server.id);
        }

        public void send_command_to_server(Models.Server server, string command, Json.Object? data = null) {
            var client = connections.get(server.id);
            if (client != null && client.is_connected()) {
                client.send_command(command, data);
            } else {
                warning("Cannot send command to %s: not connected", server.name);
            }
        }

        public void send_command_to_all(string command, Json.Object? data = null) {
            foreach (var client in connections.values) {
                if (client.is_connected()) {
                    client.send_command(command, data);
                }
            }
        }

        private void setup_client_signals(WebSocketClient client, Models.Server server) {
            client.state_changed.connect((state) => {
                debug("WebSocket state changed for %s: %s", server.name, state.to_string());
            });

            client.system_update_received.connect((metrics) => {
                debug("System update received from %s", server.name);
                server_data_updated(server, metrics);
            });

            client.alert_received.connect((alert_data) => {
                debug("Alert received from %s", server.name);
                server_alert_received(server, alert_data);
            });

            client.welcome_received.connect((welcome_data) => {
                string message = "";
                string version = "";
                string system = "";
                string daemon = "";
                string status = "";

                if (welcome_data.has_member("message")) {
                    message = welcome_data.get_string_member("message");
                }
                if (welcome_data.has_member("version")) {
                    version = welcome_data.get_string_member("version");
                }
                if (welcome_data.has_member("system")) {
                    system = welcome_data.get_string_member("system");
                }
                if (welcome_data.has_member("daemon")) {
                    daemon = welcome_data.get_string_member("daemon");
                }
                if (welcome_data.has_member("status")) {
                    status = welcome_data.get_string_member("status");
                }

                debug("Welcome message from %s: %s (v%s, system: %s, daemon: %s, status: %s)",
                      server.name, message, version, system, daemon, status);
                debug("Processing welcome message and creating initial metrics for server %s", server.name);

                // Create comprehensive system metrics from welcome data
                var metrics = new Models.SystemMetrics();
                metrics.hostname = server.hostname;

                // Parse OS information from system field
                if (system.length > 0) {
                    // Extract OS name and version from "Ubuntu 22.04.5 LTS" format
                    var parts = system.split(" ");
                    if (parts.length >= 2) {
                        metrics.os_name = parts[0];
                        metrics.os_version = string.joinv(" ", parts[1:parts.length]);
                    } else {
                        metrics.os_name = system;
                        metrics.os_version = "Unknown";
                    }
                } else {
                    metrics.os_name = "Linux";
                    metrics.os_version = "Unknown";
                }

                metrics.timestamp = new DateTime.now_local();

                // Set initial values that will be updated by system_update messages
                metrics.cpu_percent = 0.0;
                metrics.memory_percent = 0.0;
                metrics.disk_percent = 0.0;
                metrics.uptime_hours = 0.0;
                metrics.load_1min = 0.0;
                metrics.load_5min = 0.0;
                metrics.load_15min = 0.0;
                metrics.network_mbps = 0.0;
                metrics.active_users = 0;
                metrics.unresolved_alerts = 0;

                // Parse daemon status
                metrics.daemon_running = (daemon == "Running");

                // Parse system status from welcome message
                if (status.length > 0) {
                    metrics.status = metrics.parse_status_from_string(status);
                } else {
                    metrics.status = Models.SystemStatus.LIGHT;
                }

                // Update server with initial metrics and emit UI update signal for basic info
                server.update_metrics(metrics);

                // Emit signal to update UI with welcome message data (OS info, daemon status, etc.)
                server_data_updated(server, metrics);
                debug("Initial metrics and UI updated for %s with welcome message data.", server.name);
            });

            client.connection_error.connect((error_message) => {
                warning("Connection error for %s: %s", server.name, error_message);
                server.update_status(Models.ServerStatus.ERROR, error_message);
                connection_error(server, error_message);
            });

            client.state_changed.connect((state) => {
                debug("WebSocket state changed for %s: %s", server.name, state.to_string());

                switch (state) {
                    case Services.WebSocketState.CONNECTED:
                        server.update_status(Models.ServerStatus.ONLINE, "Connected");
                        server_connected(server);
                        break;
                    case Services.WebSocketState.DISCONNECTED:
                        server.update_status(Models.ServerStatus.OFFLINE, "Disconnected");
                        server_disconnected(server);
                        break;
                    case Services.WebSocketState.CONNECTING:
                        server.update_status(Models.ServerStatus.CONNECTING, "Connecting...");
                        server_status_changed(server);
                        break;
                    case Services.WebSocketState.ERROR:
                        server.update_status(Models.ServerStatus.ERROR, "Connection error");
                        server_status_changed(server);
                        break;
                }
            });

            client.users_update_received.connect((users) => {
                debug("Users update received from %s: %d users", server.name, users.size);
                server_users_updated(server, users);
            });

            client.processes_update_received.connect((processes) => {
                debug("Processes update received from %s: %u processes", server.name, processes.get_length());
                server_processes_updated(server, processes);
            });

            client.network_update_received.connect((network_data) => {
                debug("Network update received from %s", server.name);
                server_network_updated(server, network_data);
            });

            client.disk_update_received.connect((disk_data) => {
                debug("Disk update received from %s", server.name);
                server_disk_updated(server, disk_data);
            });

            client.services_update_received.connect((services) => {
                debug("Services update received from %s: %u services", server.name, services.get_length());
                server_services_updated(server, services);
            });

            client.logs_update_received.connect((logs) => {
                debug("Logs update received from %s: %u log entries", server.name, logs.get_length());
                server_logs_updated(server, logs);
            });
        }

        public void set_auto_connect(bool enabled) {
            debug("Setting auto_connect_enabled to: %s (was: %s)", enabled.to_string(), auto_connect_enabled.to_string());

            if (auto_connect_enabled == enabled) {
                debug("Auto-connect already set to %s, no change needed", enabled.to_string());
                return;
            }

            auto_connect_enabled = enabled;

            if (enabled) {
                // Connect only to disconnected servers
                debug("Auto-connect enabled - checking server connection states");
                var servers = server_manager.get_servers();
                int connected_count = 0;
                int to_connect_count = 0;

                foreach (var server in servers) {
                    if (is_server_connected(server)) {
                        connected_count++;
                        debug("Server %s already connected, skipping", server.name);
                    } else if (manually_disconnected_servers.contains(server.id)) {
                        debug("Server %s manually disconnected, clearing manual disconnect flag and connecting", server.name);
                        manually_disconnected_servers.remove(server.id);
                        debug("Cleared manual disconnect flag for %s. Remaining manually disconnected: %d",
                              server.name, manually_disconnected_servers.size);
                        to_connect_count++;
                        connect_to_server.begin(server);
                    } else {
                        to_connect_count++;
                        debug("Server %s not connected, will attempt connection", server.name);
                        connect_to_server.begin(server);
                    }
                }
                debug("Auto-connect summary: %d already connected, %d attempting connection", connected_count, to_connect_count);
            } else {
                // Disconnect from all servers and log each one
                debug("Auto-connect disabled - disconnecting all servers");
                var servers = server_manager.get_servers();
                int disconnected_count = 0;

                foreach (var server in servers) {
                    if (is_server_connected(server)) {
                        debug("Disconnecting server due to auto-connect disabled: %s", server.name);
                        system_disconnect_from_server(server);
                        disconnected_count++;
                    } else {
                        debug("Server %s already disconnected, skipping", server.name);
                    }
                    // Clear manual disconnect flags when auto-connect is disabled
                    if (manually_disconnected_servers.remove(server.id)) {
                        debug("Cleared manual disconnect flag for %s due to auto-connect disabled", server.name);
                    }
                }
                debug("Disconnected %d servers", disconnected_count);
            }
        }

        public bool get_auto_connect() {
            return auto_connect_enabled;
        }

        public void reconnect_server(Models.Server server) {
            debug("Manual reconnection requested for server: %s", server.name);
            // Clear manual disconnect flag
            if (manually_disconnected_servers.remove(server.id)) {
                debug("Removed %s from manual disconnect list", server.name);
            }
            debug("Manual disconnect list now has %d servers", manually_disconnected_servers.size);

            // Re-enable reconnection for existing client if it exists
            var existing_client = connections.get(server.id);
            if (existing_client != null) {
                existing_client.enable_reconnect();
            }

            // Connect to server
            connect_to_server.begin(server);
        }

        public bool is_manually_disconnected(Models.Server server) {
            bool result = manually_disconnected_servers.contains(server.id);
            debug("Manual disconnect check for %s: %s (total manually disconnected: %d)",
                  server.name, result.to_string(), manually_disconnected_servers.size);
            return result;
        }

        public Gee.Collection<Models.Server> get_connected_servers() {
            var connected_servers = new ArrayList<Models.Server>();

            foreach (var entry in connections.entries) {
                var server_id = entry.key;
                var client = entry.value;

                if (client.is_connected()) {
                    var server = server_manager.get_server_by_id(server_id);
                    if (server != null) {
                        connected_servers.add(server);
                    }
                }
            }

            return connected_servers;
        }

        public int get_connected_count() {
            int count = 0;
            foreach (var client in connections.values) {
                if (client.is_connected()) {
                    count++;
                }
            }
            return count;
        }

        public void request_system_info_from_all() {
            debug("Requesting system info from all connected servers");
            send_command_to_all("get_system_info");
        }

        public void request_system_info_from_server(Models.Server server) {
            debug("Requesting system info from server: %s", server.name);
            send_command_to_server(server, "get_system_info");
        }

        public void request_user_activity_from_server(Models.Server server) {
            debug("Requesting user activity from server: %s", server.name);
            send_command_to_server(server, "get_user_metrics");
        }

        public void request_alerts_from_server(Models.Server server) {
            debug("Requesting alerts from server: %s", server.name);
            send_command_to_server(server, "get_alerts");
        }

        public void request_processes_from_server(Models.Server server) {
            debug("Requesting processes from server: %s", server.name);
            send_command_to_server(server, "get_system_info");
        }

        public void request_network_info_from_server(Models.Server server) {
            debug("Requesting network info from server: %s", server.name);
            send_command_to_server(server, "get_system_info");
        }

        public void request_disk_info_from_server(Models.Server server) {
            debug("Requesting disk info from server: %s", server.name);
            send_command_to_server(server, "get_system_info");
        }

        public void request_services_from_server(Models.Server server) {
            debug("Requesting services from server: %s", server.name);
            send_command_to_server(server, "get_config");
        }

        public void request_logs_from_server(Models.Server server) {
            debug("Requesting logs from server: %s", server.name);
            send_command_to_server(server, "get_alerts");
        }

        public void ping_server(Models.Server server) {
            debug("Pinging server: %s", server.name);
            send_command_to_server(server, "ping");
        }

        public WebSocketClient? get_client(Models.Server server) {
            return connections.get(server.id);
        }

        // Method to test connection without establishing persistent WebSocket
        public async bool test_server_connection(Models.Server server) {
            debug("Testing connection to server: %s", server.name);

            var temp_client = new WebSocketClient(server);
            var connected = yield temp_client.connect_websocket(false);

            if (connected) {
                temp_client.disconnect_websocket();
            }

            return connected;
        }

        // Cleanup method
        public void cleanup() {
            debug("Cleaning up WebSocket manager");
            set_auto_connect(false);
            disconnect_all();
        }

        public override void dispose() {
            cleanup();
            base.dispose();
        }
    }
}
