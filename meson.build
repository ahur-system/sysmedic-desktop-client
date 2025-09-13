project('sysmedic-ui', ['vala', 'c'],
    version: '1.0.0',
    license: 'MIT',
    meson_version: '>= 0.56.0',
    default_options: ['warning_level=2']
)

gnome = import('gnome')
i18n = import('i18n')

# Dependencies
gtk = dependency('gtk+-3.0', version: '>= 3.22')
gee = dependency('gee-0.8')
json_glib = dependency('json-glib-1.0')
libsoup = dependency('libsoup-2.4')
libm = meson.get_compiler('c').find_library('m', required: false)

# Source files
sources = files(
    'src/main.vala',
    'src/application.vala',
    'src/window.vala',
    'src/models/server.vala',
    'src/models/system_metrics.vala',
    'src/models/user_activity.vala',
    'src/widgets/server_sidebar.vala',
    'src/widgets/metrics_panel.vala',
    'src/widgets/user_panel.vala',
    'src/widgets/add_server_dialog.vala',
    'src/widgets/disconnect_screen.vala',
    'src/widgets/preferences_dialog.vala',
    'src/services/api_client.vala',
    'src/services/server_manager.vala',
    'src/services/websocket_manager.vala',
    'src/services/websocket_client.vala'
)

# Compile resources
gresource = gnome.compile_resources(
    'sysmedic-ui-resources',
    'data/resources.xml',
    source_dir: 'data',
    c_name: 'sysmedic_ui'
)

# Create executable
executable('sysmedic-ui',
    sources + [gresource],
    dependencies: [gtk, gee, json_glib, libsoup, libm],
    install: true
)

# Desktop file
install_data(
    'data/io.github.sysmedic.SysMedicUI.desktop',
    install_dir: join_paths(get_option('datadir'), 'applications')
)

# Icon
install_data(
    'data/io.github.sysmedic.SysMedicUI.svg',
    install_dir: join_paths(get_option('datadir'), 'icons', 'hicolor', 'scalable', 'apps')
)

# AppData
install_data(
    'data/io.github.sysmedic.SysMedicUI.appdata.xml',
    install_dir: join_paths(get_option('datadir'), 'metainfo')
)
