using Gtk;

namespace SysMedicUI {
    public static int main(string[] args) {
        Gtk.init(ref args);

        // Initialize the application
        var app = new Application();
        return app.run(args);
    }
}
