#include "my_application.h"

#include <flutter_linux/flutter_linux.h>

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

namespace {
constexpr char kManager[] = "org.freedesktop.NetworkManager";
constexpr char kManagerPath[] = "/org/freedesktop/NetworkManager";
constexpr char kActive[] = "org.freedesktop.NetworkManager.Connection.Active";
constexpr char kWireless[] = "org.freedesktop.NetworkManager.Device.Wireless";
constexpr char kIp4[] = "org.freedesktop.NetworkManager.IP4Config";

// Request only individual properties so no network identifiers are collected.
GVariant* ReadProperty(GDBusConnection* bus, const char* path,
                       const char* interface, const char* name) {
  g_autoptr(GVariant) reply = g_dbus_connection_call_sync(
      bus, kManager, path, "org.freedesktop.DBus.Properties", "Get",
      g_variant_new("(ss)", interface, name), G_VARIANT_TYPE("(v)"),
      G_DBUS_CALL_FLAGS_NO_AUTO_START, 500, nullptr, nullptr);
  if (!reply) return nullptr;
  GVariant* value = nullptr;
  g_variant_get(reply, "(v)", &value);
  return value;
}

void ReadLink(FlValue* link) {
  g_autoptr(GDBusConnection) bus =
      g_bus_get_sync(G_BUS_TYPE_SYSTEM, nullptr, nullptr);
  if (!bus) return;
  g_autoptr(GVariant) primary =
      ReadProperty(bus, kManagerPath, kManager, "PrimaryConnection");
  if (!primary) return;
  const char* active = g_variant_get_string(primary, nullptr);
  if (g_str_equal(active, "/")) return;
  g_autoptr(GVariant) type = ReadProperty(bus, active, kActive, "Type");
  if (!type) return;
  const char* name = g_variant_get_string(type, nullptr);
  if (!g_str_equal(name, "802-11-wireless")) {
    if (g_str_equal(name, "802-3-ethernet") || g_str_equal(name, "gsm") ||
        g_str_equal(name, "cdma")) {
      fl_value_set_string_take(link, "wifi", fl_value_new_bool(FALSE));
    }
    return;
  }
  g_autoptr(GVariant) devices = ReadProperty(bus, active, kActive, "Devices");
  if (!devices || g_variant_n_children(devices) != 1) return;
  const char* device = nullptr;
  g_variant_get_child(devices, 0, "&o", &device);
  g_autoptr(GVariant) mode = ReadProperty(bus, device, kWireless, "Mode");
  constexpr guint32 kInfrastructure = 2;  // NM_802_11_MODE_INFRA
  if (!mode || g_variant_get_uint32(mode) != kInfrastructure) return;
  fl_value_set_string_take(link, "wifi", fl_value_new_bool(TRUE));

  // NetworkManager reports the station's TX bitrate in kbit/s.
  g_autoptr(GVariant) rate = ReadProperty(bus, device, kWireless, "Bitrate");
  if (rate && g_variant_get_uint32(rate) > 0) {
    fl_value_set_string_take(link, "txMbps",
                             fl_value_new_float(g_variant_get_uint32(rate) / 1000.0));
  }
  g_autoptr(GVariant) config = ReadProperty(bus, active, kActive, "Ip4Config");
  if (!config || g_str_equal(g_variant_get_string(config, nullptr), "/")) return;
  g_autoptr(GVariant) gateway = ReadProperty(
      bus, g_variant_get_string(config, nullptr), kIp4, "Gateway");
  if (!gateway) return;
  const char* address = g_variant_get_string(gateway, nullptr);
  g_autoptr(GInetAddress) ip = g_inet_address_new_from_string(address);
  if (!ip || g_inet_address_get_family(ip) != G_SOCKET_FAMILY_IPV4) return;
  const auto first = g_inet_address_to_bytes(ip)[0];
  if (first > 0 && first < 224 && first != 127) {
    fl_value_set_string_take(link, "gateway", fl_value_new_string(address));
  }
}

void HandleLinkCall(FlMethodChannel*, FlMethodCall* call, gpointer) {
  if (!g_str_equal(fl_method_call_get_name(call), "readLink")) {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  g_autoptr(GTask) task = g_task_new(
      call, nullptr,
      [](GObject* source, GAsyncResult* result, gpointer) {
        g_autoptr(FlValue) link = static_cast<FlValue*>(
            g_task_propagate_pointer(G_TASK(result), nullptr));
        fl_method_call_respond_success(FL_METHOD_CALL(source), link, nullptr);
      },
      nullptr);
  g_task_run_in_thread(task, [](GTask* task, gpointer, gpointer, GCancellable*) {
    FlValue* link = fl_value_new_map();
    ReadLink(link);
    g_task_return_pointer(task, link, [](gpointer value) {
      fl_value_unref(static_cast<FlValue*>(value));
    });
  });
}
}  // namespace

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_default_size(window, 1280, 720);

  // If you want to use a header bar, uncomment the following lines.
  // Header bars are commonly used in GNOME based desktop environments and
  // allow additional widgets to be added to the title bar.
  // See https://docs.gtk.org/gtk3/class.HeaderBar.html
  // GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
  // gtk_widget_show(GTK_WIDGET(header_bar));
  // gtk_header_bar_set_show_close_button(header_bar, TRUE);
  // gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));

  gtk_window_set_title(window, "Klangtix");

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  g_autofree gchar* data_dir =
      g_path_get_dirname(fl_dart_project_get_assets_path(project));
  g_autofree gchar* icon_path =
      g_build_filename(data_dir, "klangtix.png", nullptr);
  gtk_window_set_icon_from_file(window, icon_path, nullptr);

  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  // Background defaults to black, override it here if necessary, e.g. #00000000
  // for transparent.
  gdk_rgba_parse(&background_color, "#000000");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  // Show the window when Flutter renders.
  // Requires the view to be realized so we can start rendering.
  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  g_autoptr(FlMethodChannel) channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "io.klangtix.app/ktix", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, HandleLinkCall, nullptr,
                                            nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application,
                                                  gchar*** arguments,
                                                  int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
    g_warning("Failed to register: %s", error->message);
    *exit_status = 1;
    return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  // MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line =
      my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
