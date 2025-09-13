using Gee;
using Json;

namespace SysMedicUI.Services {
    public class ServerManager : GLib.Object {
        private ArrayList<Models.Server> servers;
        private string config_file_path;
        private Models.Server? current_server = null;

        public signal void server_added(Models.Server server);
        public signal void server_removed(Models.Server server);
        public signal void server_updated(Models.Server server);
        public signal void current_server_changed(Models.Server? server);

        public ServerManager() {
            servers = new ArrayList<Models.Server>();

            // Set config file path
            var config_dir = Environment.get_user_config_dir();
            var app_config_dir = GLib.Path.build_filename(config_dir, "sysmedic-ui");

            // Ensure config directory exists
            try {
                var dir = File.new_for_path(app_config_dir);
                if (!dir.query_exists()) {
                    dir.make_directory_with_parents();
                }
            } catch (Error e) {
                warning("Failed to create config directory: %s", e.message);
            }

            config_file_path = GLib.Path.build_filename(app_config_dir, "servers.json");

            // Load existing servers
            load_servers();
        }

        public ArrayList<Models.Server> get_servers() {
            return servers;
        }

        public Models.Server? get_current_server() {
            return current_server;
        }

        public void set_current_server(Models.Server? server) {
            current_server = server;
            current_server_changed(server);
        }

        public Models.Server? get_server_by_id(string id) {
            foreach (var server in servers) {
                if (server.id == id) {
                    return server;
                }
            }
            return null;
        }

        public void add_server(Models.Server server) {
            servers.add(server);
            server_added(server);
            save_servers();
        }

        public bool remove_server(Models.Server server) {
            if (servers.contains(server)) {
                if (current_server == server) {
                    current_server = null;
                    current_server_changed(null);
                }

                servers.remove(server);
                server_removed(server);
                save_servers();
                return true;
            }
            return false;
        }

        public bool remove_server_by_id(string id) {
            var server = get_server_by_id(id);
            if (server != null) {
                return remove_server(server);
            }
            return false;
        }

        public void update_server(Models.Server server) {
            server_updated(server);
            save_servers();
        }

        public void save_servers() {
            try {
                var json_array = new Json.Array();

                foreach (var server in servers) {
                    json_array.add_object_element(server.to_json());
                }

                var root = new Json.Node(Json.NodeType.ARRAY);
                root.set_array(json_array);

                var generator = new Json.Generator();
                generator.set_root(root);
                generator.pretty = true;

                var json_string = generator.to_data(null);

                var file = File.new_for_path(config_file_path);
                var stream = file.replace(null, false, FileCreateFlags.REPLACE_DESTINATION);
                var data_stream = new DataOutputStream(stream);
                data_stream.put_string(json_string);
                data_stream.close();

                debug("Saved %d servers to %s", servers.size, config_file_path);
            } catch (Error e) {
                warning("Failed to save servers: %s", e.message);
            }
        }

        private void load_servers() {
            try {
                var file = File.new_for_path(config_file_path);
                if (!file.query_exists()) {
                    debug("No server config file found at %s", config_file_path);
                    return;
                }

                uint8[] content_data;
                file.load_contents(null, out content_data, null);
                string content = (string)content_data;

                var parser = new Json.Parser();
                parser.load_from_data(content);

                var root = parser.get_root();
                if (root.get_node_type() != Json.NodeType.ARRAY) {
                    warning("Invalid server config file format");
                    return;
                }

                var json_array = root.get_array();
                json_array.foreach_element((array, index, element) => {
                    try {
                        var server_obj = element.get_object();
                        var server = new Models.Server.from_json(server_obj);
                        servers.add(server);
                    } catch (Error e) {
                        warning("Failed to load server at index %u: %s", index, e.message);
                    }
                });

                debug("Loaded %d servers from %s", servers.size, config_file_path);
            } catch (Error e) {
                warning("Failed to load servers: %s", e.message);
            }
        }

        public int get_server_count() {
            return servers.size;
        }

        public int get_online_server_count() {
            int count = 0;
            foreach (var server in servers) {
                if (server.is_connected()) {
                    count++;
                }
            }
            return count;
        }

        public ArrayList<Models.Server> get_online_servers() {
            var online_servers = new ArrayList<Models.Server>();
            foreach (var server in servers) {
                if (server.is_connected()) {
                    online_servers.add(server);
                }
            }
            return online_servers;
        }

        public ArrayList<Models.Server> get_servers_with_alerts() {
            var alert_servers = new ArrayList<Models.Server>();
            foreach (var server in servers) {
                if (server.unresolved_alerts > 0) {
                    alert_servers.add(server);
                }
            }
            return alert_servers;
        }

        public bool validate_server_connection(Models.Server server) {
            // Basic validation
            if (server.hostname == null || server.hostname.length == 0) {
                return false;
            }

            if (server.port <= 0 || server.port > 65535) {
                return false;
            }

            // TODO: Add actual network connectivity check
            // For now, just return true for basic validation
            return true;
        }

        public void refresh_all_servers() {
            foreach (var server in servers) {
                refresh_server(server);
            }
        }

        public void refresh_server(Models.Server server) {
            // TODO: Implement actual API call to refresh server data
            // For now, just update the timestamp
            server.last_seen = new DateTime.now_local();
            server_updated(server);
        }
    }
}
