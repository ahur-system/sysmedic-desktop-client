using Soup;
using Json;
using Gee;

namespace SysMedicUI.Services {
    public class ApiClient : GLib.Object {
        private Soup.Session session;
        private uint timeout_seconds = 30;
        private WebSocketManager? websocket_manager = null;

        public ApiClient() {
            session = new Soup.Session();
            session.timeout = timeout_seconds;
            session.user_agent = "SysMedic-UI/1.0.0";
        }

        public void set_websocket_manager(WebSocketManager manager) {
            this.websocket_manager = manager;
        }

        public async Models.SystemMetrics? fetch_system_metrics(Models.Server server) throws Error {
            var url = @"$(server.get_base_url())/api/metrics";

            try {
                var message = new Soup.Message("GET", url);
                add_auth_headers(message, server);

                var response = yield send_async_message(message);
                if (response == null) {
                    throw new IOError.FAILED("No response received");
                }

                var parser = new Json.Parser();
                parser.load_from_data(response);

                var root = parser.get_root();
                if (root.get_node_type() != Json.NodeType.OBJECT) {
                    throw new IOError.INVALID_DATA("Invalid response format");
                }

                var json_obj = root.get_object();
                return new Models.SystemMetrics.from_json(json_obj);

            } catch (Error e) {
                server.update_status(Models.ServerStatus.ERROR, e.message);
                throw e;
            }
        }

        public async ArrayList<Models.UserActivity>? fetch_user_activity(Models.Server server) throws Error {
            var url = @"$(server.get_base_url())/api/users";

            try {
                var message = new Soup.Message("GET", url);
                add_auth_headers(message, server);

                var response = yield send_async_message(message);
                if (response == null) {
                    throw new IOError.FAILED("No response received");
                }

                var parser = new Json.Parser();
                parser.load_from_data(response);

                var root = parser.get_root();
                if (root.get_node_type() != Json.NodeType.ARRAY) {
                    throw new IOError.INVALID_DATA("Invalid response format");
                }

                var users = new ArrayList<Models.UserActivity>();
                var json_array = root.get_array();

                json_array.foreach_element((array, index, element) => {
                    try {
                        var user_obj = element.get_object();
                        var user = new Models.UserActivity.from_json(user_obj);
                        users.add(user);
                    } catch (Error e) {
                        warning("Failed to parse user at index %u: %s", index, e.message);
                    }
                });

                return users;

            } catch (Error e) {
                server.update_status(Models.ServerStatus.ERROR, e.message);
                throw e;
            }
        }

        public async Json.Object? fetch_server_status(Models.Server server) throws Error {
            var url = @"$(server.get_base_url())/api/status";

            try {
                var message = new Soup.Message("GET", url);
                add_auth_headers(message, server);

                var response = yield send_async_message(message);
                if (response == null) {
                    throw new IOError.FAILED("No response received");
                }

                var parser = new Json.Parser();
                parser.load_from_data(response);

                var root = parser.get_root();
                if (root.get_node_type() != Json.NodeType.OBJECT) {
                    throw new IOError.INVALID_DATA("Invalid response format");
                }

                return root.get_object();

            } catch (Error e) {
                server.update_status(Models.ServerStatus.ERROR, e.message);
                throw e;
            }
        }

        public async Json.Array? fetch_alerts(Models.Server server, string? period = null) throws Error {
            var url = @"$(server.get_base_url())/api/alerts";
            if (period != null) {
                url += @"?period=$period";
            }

            try {
                var message = new Soup.Message("GET", url);
                add_auth_headers(message, server);

                var response = yield send_async_message(message);
                if (response == null) {
                    throw new IOError.FAILED("No response received");
                }

                var parser = new Json.Parser();
                parser.load_from_data(response);

                var root = parser.get_root();
                if (root.get_node_type() != Json.NodeType.ARRAY) {
                    throw new IOError.INVALID_DATA("Invalid response format");
                }

                return root.get_array();

            } catch (Error e) {
                server.update_status(Models.ServerStatus.ERROR, e.message);
                throw e;
            }
        }

        public async bool test_connection(Models.Server server) {
            try {
                server.update_status(Models.ServerStatus.CONNECTING);

                // Try WebSocket connection first (for real SysMedic servers)
                if (websocket_manager != null) {
                    debug("Testing WebSocket connection to %s", server.hostname);
                    var ws_success = yield websocket_manager.test_server_connection(server);
                    if (ws_success) {
                        server.update_status(Models.ServerStatus.ONLINE);
                        return true;
                    }
                }

                // Fallback to HTTP API test
                debug("Testing HTTP API connection to %s", server.hostname);
                var status = yield fetch_server_status(server);
                if (status != null) {
                    server.update_status(Models.ServerStatus.ONLINE);
                    return true;
                }
            } catch (Error e) {
                debug("Connection test failed for %s: %s", server.hostname, e.message);
                server.update_status(Models.ServerStatus.ERROR, e.message);
            }

            return false;
        }

        public async void refresh_server_data(Models.Server server) {
            // If WebSocket is connected, request data through WebSocket
            if (websocket_manager != null && websocket_manager.is_server_connected(server)) {
                debug("Requesting data via WebSocket for %s", server.hostname);
                websocket_manager.request_system_info_from_server(server);
                websocket_manager.request_user_activity_from_server(server);
                websocket_manager.request_alerts_from_server(server);
                return;
            }

            // Fallback to HTTP API
            try {
                server.update_status(Models.ServerStatus.CONNECTING);

                // Fetch system metrics
                var metrics = yield fetch_system_metrics(server);
                if (metrics != null) {
                    server.update_metrics(metrics);
                }

                // Fetch user activity
                var users = yield fetch_user_activity(server);
                if (users != null) {
                    server.update_users(users);
                }

                // Fetch alert count
                try {
                    var alerts = yield fetch_alerts(server, "24h");
                    if (alerts != null) {
                        server.unresolved_alerts = (int)alerts.get_length();
                    }
                } catch (Error e) {
                    // Alert fetching is optional, don't fail the whole refresh
                    debug("Failed to fetch alerts for %s: %s", server.hostname, e.message);
                }

                server.update_status(Models.ServerStatus.ONLINE);

            } catch (Error e) {
                warning("Failed to refresh server %s: %s", server.hostname, e.message);
                server.update_status(Models.ServerStatus.ERROR, e.message);
            }
        }

        private void add_auth_headers(Soup.Message message, Models.Server server) {
            // Add API key if available
            if (server.api_key != null && server.api_key.length > 0) {
                message.request_headers.append("Authorization", @"Bearer $(server.api_key)");
            }
            // Add basic auth if username/password available
            else if (server.username != null && server.password != null) {
                var credentials = @"$(server.username):$(server.password)";
                var encoded = Base64.encode(credentials.data);
                message.request_headers.append("Authorization", @"Basic $encoded");
            }

            // Add standard headers
            message.request_headers.append("Accept", "application/json");
            message.request_headers.append("Content-Type", "application/json");
        }

        private async string? send_async_message(Soup.Message message) throws Error {
            SourceFunc callback = send_async_message.callback;
            string? response_body = null;
            Error? error = null;

            session.queue_message(message, (session, msg) => {
                if (msg.status_code == Soup.Status.OK) {
                    response_body = (string)msg.response_body.data;
                } else if (msg.status_code == Soup.Status.CANCELLED) {
                    error = new IOError.CANCELLED("Request was cancelled");
                } else if (msg.status_code == Soup.Status.CANT_CONNECT) {
                    error = new IOError.CONNECTION_REFUSED("Cannot connect to server");
                } else if (msg.status_code == Soup.Status.REQUEST_TIMEOUT) {
                    error = new IOError.TIMED_OUT("Request timed out");
                } else if (msg.status_code == Soup.Status.UNAUTHORIZED) {
                    error = new IOError.PERMISSION_DENIED("Authentication failed");
                } else if (msg.status_code == Soup.Status.NOT_FOUND) {
                    error = new IOError.NOT_FOUND("API endpoint not found");
                } else {
                    error = new IOError.FAILED(@"HTTP error: $(msg.status_code) $(msg.reason_phrase)");
                }

                Idle.add((owned)callback);
            });

            yield;

            if (error != null) {
                throw error;
            }

            return response_body;
        }

        public void set_timeout(uint seconds) {
            timeout_seconds = seconds;
            session.timeout = seconds;
        }

        public void cancel_all_requests() {
            session.abort();
        }



        // Method to enable/disable real-time WebSocket connections
        public async bool connect_realtime(Models.Server server) {
            if (websocket_manager != null) {
                return yield websocket_manager.connect_to_server(server);
            }
            return false;
        }

        public void disconnect_realtime(Models.Server server) {
            if (websocket_manager != null) {
                websocket_manager.disconnect_from_server(server);
            }
        }

        public bool is_realtime_connected(Models.Server server) {
            if (websocket_manager != null) {
                return websocket_manager.is_server_connected(server);
            }
            return false;
        }
    }
}
