#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#include <gdk/gdkkeysyms.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include <algorithm>
#include <cstring>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

constexpr const char* kWindowControlChannel = "cove_player/window_control";
constexpr int kDefaultWindowWidth = 1360;
constexpr int kDefaultWindowHeight = 840;
constexpr int kMinimumWindowWidth = 960;
constexpr int kMinimumWindowHeight = 600;
constexpr const char* kStateGroup = "window";

gchar* GetWindowStatePath() {
  return g_build_filename(g_get_user_config_dir(), "cove_player",
                          "window_state.ini", nullptr);
}

void LoadWindowState(int* width, int* height, gboolean* maximized) {
  *width = kDefaultWindowWidth;
  *height = kDefaultWindowHeight;
  *maximized = FALSE;

  g_autofree gchar* path = GetWindowStatePath();
  g_autoptr(GKeyFile) key_file = g_key_file_new();
  if (!g_key_file_load_from_file(key_file, path, G_KEY_FILE_NONE, nullptr)) {
    return;
  }

  GError* error = nullptr;
  gint saved_width = g_key_file_get_integer(key_file, kStateGroup, "width", &error);
  if (error == nullptr && saved_width >= kMinimumWindowWidth) {
    *width = saved_width;
  }
  g_clear_error(&error);

  gint saved_height = g_key_file_get_integer(key_file, kStateGroup, "height", &error);
  if (error == nullptr && saved_height >= kMinimumWindowHeight) {
    *height = saved_height;
  }
  g_clear_error(&error);

  gboolean saved_max = g_key_file_get_boolean(key_file, kStateGroup, "maximized", &error);
  if (error == nullptr) {
    *maximized = saved_max;
  }
  g_clear_error(&error);
}

void ClampWindowSizeToMonitor(GtkWindow* window, int* width, int* height) {
  GdkDisplay* display = gtk_widget_get_display(GTK_WIDGET(window));
  if (display == nullptr) return;
  GdkMonitor* monitor = gdk_display_get_primary_monitor(display);
  if (monitor == nullptr) {
    monitor = gdk_display_get_monitor(display, 0);
  }
  if (monitor == nullptr) return;

  GdkRectangle workarea{};
  gdk_monitor_get_workarea(monitor, &workarea);
  if (workarea.width > kMinimumWindowWidth) {
    *width = std::min(*width, workarea.width);
  }
  if (workarea.height > kMinimumWindowHeight) {
    *height = std::min(*height, workarea.height);
  }
  *width = std::max(*width, kMinimumWindowWidth);
  *height = std::max(*height, kMinimumWindowHeight);
}

void SaveWindowState(int width, int height, gboolean maximized) {
  g_autofree gchar* path = GetWindowStatePath();
  g_autofree gchar* dir = g_path_get_dirname(path);
  if (g_mkdir_with_parents(dir, 0700) != 0) return;

  g_autoptr(GKeyFile) key_file = g_key_file_new();
  g_key_file_set_integer(key_file, kStateGroup, "width",
                         std::max(width, kMinimumWindowWidth));
  g_key_file_set_integer(key_file, kStateGroup, "height",
                         std::max(height, kMinimumWindowHeight));
  g_key_file_set_boolean(key_file, kStateGroup, "maximized", maximized);

  gsize length = 0;
  g_autofree gchar* data = g_key_file_to_data(key_file, &length, nullptr);
  if (data != nullptr) {
    g_file_set_contents(path, data, static_cast<gssize>(length), nullptr);
  }
}

void SetWindowIconFromBundle(GtkWindow* window) {
  GtkIconTheme* theme = gtk_icon_theme_get_default();
  if (theme != nullptr && gtk_icon_theme_has_icon(theme, APPLICATION_ID)) {
    gtk_window_set_icon_name(window, APPLICATION_ID);
    return;
  }

  g_autofree gchar* executable = g_file_read_link("/proc/self/exe", nullptr);
  if (executable == nullptr) return;
  g_autofree gchar* bundle_dir = g_path_get_dirname(executable);

  const char* candidates[] = {
      "assets/images/cove_icon_mint.png",
      "assets/images/cove_logo.jpg",
  };
  for (const char* rel_path : candidates) {
    g_autofree gchar* icon_path = g_build_filename(
        bundle_dir, "data", "flutter_assets", rel_path, nullptr);
    if (!g_file_test(icon_path, G_FILE_TEST_EXISTS)) continue;
    g_autoptr(GError) error = nullptr;
    g_autoptr(GdkPixbuf) icon = gdk_pixbuf_new_from_file(icon_path, &error);
    if (icon != nullptr) {
      gtk_window_set_icon(window, icon);
      return;
    }
  }
}

void ApplyGtkDarkTheme(gboolean prefer_dark) {
  GtkSettings* settings = gtk_settings_get_default();
  if (settings == nullptr) return;
  g_object_set(settings, "gtk-application-prefer-dark-theme", prefer_dark,
               nullptr);
}

bool ShouldQueueOpenArgument(const char* arg) {
  if (arg == nullptr || arg[0] == '\0') return false;
  if (arg[0] == '-') return false;
  if (std::strlen(arg) > 32768) return false;
  return true;
}

}  // namespace

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* main_window;
  FlMethodChannel* window_control_channel;
  std::vector<std::string>* pending_open_requests;
  gboolean fullscreen;
  gboolean maximized;
  int last_window_width;
  int last_window_height;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static void emit_bool_event(MyApplication* self,
                            const char* method,
                            gboolean value) {
  if (self->window_control_channel == nullptr) return;
  g_autoptr(FlValue) arg = fl_value_new_bool(value);
  fl_method_channel_invoke_method(self->window_control_channel, method, arg,
                                  nullptr, nullptr, nullptr);
}

static void notify_open_requests_changed(MyApplication* self) {
  if (self->window_control_channel == nullptr) return;
  if (self->pending_open_requests == nullptr ||
      self->pending_open_requests->empty()) {
    return;
  }
  fl_method_channel_invoke_method(self->window_control_channel,
                                  "openMediaRequestsChanged", nullptr, nullptr,
                                  nullptr, nullptr);
}

static void queue_open_request(MyApplication* self, const char* raw) {
  if (!ShouldQueueOpenArgument(raw)) return;
  if (self->pending_open_requests == nullptr) {
    self->pending_open_requests = new std::vector<std::string>();
  }
  // Convert relative filesystem paths to absolute paths when not a URI.
  std::string value(raw);
  if (value.find("://") == std::string::npos && !g_path_is_absolute(raw)) {
    g_autofree gchar* cwd = g_get_current_dir();
    g_autofree gchar* abs = g_build_filename(cwd, raw, nullptr);
    value = abs;
  }
  self->pending_open_requests->push_back(std::move(value));
}

static gboolean set_fullscreen(MyApplication* self, gboolean enabled) {
  if (self->main_window == nullptr) return FALSE;
  if (enabled) {
    gtk_window_fullscreen(self->main_window);
  } else {
    gtk_window_unfullscreen(self->main_window);
  }
  self->fullscreen = enabled;
  emit_bool_event(self, "fullscreenChanged", enabled);
  return TRUE;
}

static void window_control_method_call_cb(FlMethodChannel* channel,
                                          FlMethodCall* method_call,
                                          gpointer user_data) {
  (void)channel;
  MyApplication* self = MY_APPLICATION(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  g_autoptr(FlMethodResponse) response = nullptr;

  if (std::strcmp(method, "setFullscreen") == 0) {
    gboolean enabled =
        (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL)
            ? fl_value_get_bool(args)
            : FALSE;
    gboolean ok = set_fullscreen(self, enabled);
    g_autoptr(FlValue) result = fl_value_new_bool(ok);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else if (std::strcmp(method, "toggleMaximize") == 0) {
    if (self->main_window != nullptr) {
      if (self->maximized) {
        gtk_window_unmaximize(self->main_window);
      } else {
        gtk_window_maximize(self->main_window);
      }
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (std::strcmp(method, "minimize") == 0) {
    if (self->main_window != nullptr) {
      gtk_window_iconify(self->main_window);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (std::strcmp(method, "close") == 0) {
    if (self->main_window != nullptr) {
      gtk_window_close(self->main_window);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (std::strcmp(method, "startDrag") == 0) {
    if (self->main_window != nullptr && !self->maximized && !self->fullscreen) {
      GdkEvent* event = gtk_get_current_event();
      if (event != nullptr && event->type == GDK_BUTTON_PRESS) {
        gtk_window_begin_move_drag(
            self->main_window, event->button.button,
            static_cast<gint>(event->button.x_root),
            static_cast<gint>(event->button.y_root), event->button.time);
      }
      if (event != nullptr) gdk_event_free(event);
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (std::strcmp(method, "setPlayerWindowAlwaysOnTop") == 0) {
    gboolean enabled =
        (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL)
            ? fl_value_get_bool(args)
            : FALSE;
    if (self->main_window != nullptr) {
      gtk_window_set_keep_above(self->main_window, enabled);
    }
    g_autoptr(FlValue) result = fl_value_new_bool(self->main_window != nullptr);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else if (std::strcmp(method, "setWindowTheme") == 0) {
    gboolean dark =
        (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_BOOL)
            ? fl_value_get_bool(args)
            : TRUE;
    ApplyGtkDarkTheme(dark);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else if (std::strcmp(method, "takePendingOpenRequests") == 0) {
    g_autoptr(FlValue) list = fl_value_new_list();
    if (self->pending_open_requests != nullptr) {
      for (const std::string& req : *self->pending_open_requests) {
        fl_value_append_take(list, fl_value_new_string(req.c_str()));
      }
      self->pending_open_requests->clear();
    }
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(list));
  } else if (std::strcmp(method, "getOpenMediaAssociationStatus") == 0) {
    g_autoptr(FlValue) map = fl_value_new_map();
    fl_value_set_string_take(map, "fileTypesRegistered",
                             fl_value_new_bool(FALSE));
    fl_value_set_string_take(map, "protocolRegistered",
                             fl_value_new_bool(FALSE));
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(map));
  } else if (std::strcmp(method, "setPlayerWindowMode") == 0 ||
             std::strcmp(method, "setDimSecondaryDisplays") == 0 ||
             std::strcmp(method, "setTaskbarPlaybackState") == 0 ||
             std::strcmp(method, "registerOpenMediaAssociations") == 0 ||
             std::strcmp(method, "unregisterOpenMediaAssociations") == 0) {
    g_autoptr(FlValue) result = fl_value_new_bool(FALSE);
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  } else if (std::strcmp(method, "setSystemMediaCommandEnabled") == 0) {
    response = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  } else {
    response = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }

  g_autoptr(GError) error = nullptr;
  if (!fl_method_call_respond(method_call, response, &error)) {
    g_warning("Failed to respond to %s: %s", method, error->message);
  }
}

static gboolean on_window_state_event(GtkWidget* widget,
                                      GdkEventWindowState* event,
                                      gpointer user_data) {
  (void)widget;
  MyApplication* self = MY_APPLICATION(user_data);

  if (event->changed_mask & GDK_WINDOW_STATE_FULLSCREEN) {
    const gboolean is_fullscreen =
        (event->new_window_state & GDK_WINDOW_STATE_FULLSCREEN) != 0;
    if (self->fullscreen != is_fullscreen) {
      self->fullscreen = is_fullscreen;
      emit_bool_event(self, "fullscreenChanged", is_fullscreen);
    }
  }
  if (event->changed_mask & GDK_WINDOW_STATE_MAXIMIZED) {
    const gboolean is_maximized =
        (event->new_window_state & GDK_WINDOW_STATE_MAXIMIZED) != 0;
    if (self->maximized != is_maximized) {
      self->maximized = is_maximized;
      emit_bool_event(self, "windowStateChanged", is_maximized);
    }
  }
  return FALSE;
}

static gboolean on_configure_event(GtkWidget* widget,
                                   GdkEventConfigure* event,
                                   gpointer user_data) {
  (void)widget;
  MyApplication* self = MY_APPLICATION(user_data);
  if (!self->maximized && !self->fullscreen &&
      event->width >= kMinimumWindowWidth &&
      event->height >= kMinimumWindowHeight) {
    self->last_window_width = event->width;
    self->last_window_height = event->height;
  }
  return FALSE;
}

static gboolean on_key_press_event(GtkWidget* widget,
                                   GdkEventKey* event,
                                   gpointer user_data) {
  (void)widget;
  MyApplication* self = MY_APPLICATION(user_data);
  if (event->keyval == GDK_KEY_F11) {
    set_fullscreen(self, !self->fullscreen);
    return TRUE;
  }
  if (event->keyval == GDK_KEY_Escape && self->fullscreen) {
    set_fullscreen(self, FALSE);
    return TRUE;
  }
  return FALSE;
}

static gboolean on_window_delete_event(GtkWidget* widget,
                                       GdkEvent* event,
                                       gpointer user_data) {
  (void)widget;
  (void)event;
  MyApplication* self = MY_APPLICATION(user_data);
  SaveWindowState(self->last_window_width, self->last_window_height,
                  self->maximized);
  return FALSE;
}

static void on_window_destroy(GtkWidget* widget, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (self->main_window == GTK_WINDOW(widget)) {
    self->main_window = nullptr;
    g_clear_object(&self->window_control_channel);
  }
}

// Called when first Flutter frame received.
static void first_frame_cb(MyApplication* self, FlView* view) {
  GtkWidget* window = gtk_widget_get_toplevel(GTK_WIDGET(view));
  if (self->maximized) {
    gtk_window_maximize(GTK_WINDOW(window));
  }
  gtk_widget_show(window);
  gtk_window_present(GTK_WINDOW(window));
  notify_open_requests_changed(self);
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->main_window != nullptr) {
    gtk_window_present(self->main_window);
    notify_open_requests_changed(self);
    return;
  }

  ApplyGtkDarkTheme(TRUE);

  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->main_window = window;

  gtk_window_set_decorated(window, TRUE);
  gtk_window_set_title(window, "CovePlayer");
  SetWindowIconFromBundle(window);

  int initial_width = kDefaultWindowWidth;
  int initial_height = kDefaultWindowHeight;
  gboolean initial_maximized = FALSE;
  LoadWindowState(&initial_width, &initial_height, &initial_maximized);
  ClampWindowSizeToMonitor(window, &initial_width, &initial_height);
  self->last_window_width = initial_width;
  self->last_window_height = initial_height;
  self->maximized = initial_maximized;
  self->fullscreen = FALSE;

  GdkGeometry geometry{};
  geometry.min_width = kMinimumWindowWidth;
  geometry.min_height = kMinimumWindowHeight;
  gtk_window_set_geometry_hints(window, nullptr, &geometry, GDK_HINT_MIN_SIZE);
  gtk_window_set_default_size(window, initial_width, initial_height);

  g_signal_connect(window, "window-state-event",
                   G_CALLBACK(on_window_state_event), self);
  g_signal_connect(window, "configure-event", G_CALLBACK(on_configure_event),
                   self);
  g_signal_connect(window, "key-press-event", G_CALLBACK(on_key_press_event),
                   self);
  g_signal_connect(window, "delete-event", G_CALLBACK(on_window_delete_event),
                   self);
  g_signal_connect(window, "destroy", G_CALLBACK(on_window_destroy), self);

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(
      project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  GdkRGBA background_color;
  gdk_rgba_parse(&background_color, "#121418");
  fl_view_set_background_color(view, &background_color);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  g_signal_connect_swapped(view, "first-frame", G_CALLBACK(first_frame_cb),
                           self);
  gtk_widget_realize(GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  FlEngine* engine = fl_view_get_engine(view);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->window_control_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(engine), kWindowControlChannel,
      FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      self->window_control_channel, window_control_method_call_cb, self,
      nullptr);

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::command_line (single-instance forwarded args).
static int my_application_command_line(GApplication* application,
                                       GApplicationCommandLine* command_line) {
  MyApplication* self = MY_APPLICATION(application);
  gint argc = 0;
  gchar** argv = g_application_command_line_get_arguments(command_line, &argc);

  if (self->dart_entrypoint_arguments == nullptr && argv != nullptr) {
    self->dart_entrypoint_arguments = g_strdupv(argv + 1);
  }
  for (gint i = 1; i < argc; ++i) {
    queue_open_request(self, argv[i]);
  }
  g_strfreev(argv);

  g_application_activate(application);
  return 0;
}

// Implements GApplication::open.
static void my_application_open(GApplication* application,
                                GFile** files,
                                gint n_files,
                                const gchar* hint) {
  (void)hint;
  MyApplication* self = MY_APPLICATION(application);
  for (gint i = 0; i < n_files; ++i) {
    g_autofree gchar* uri = g_file_get_uri(files[i]);
    if (uri != nullptr) {
      queue_open_request(self, uri);
    }
  }
  g_application_activate(application);
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->main_window != nullptr) {
    SaveWindowState(self->last_window_width, self->last_window_height,
                    self->maximized);
  }
  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  g_clear_object(&self->window_control_channel);
  delete self->pending_open_requests;
  self->pending_open_requests = nullptr;
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->command_line = my_application_command_line;
  G_APPLICATION_CLASS(klass)->open = my_application_open;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {
  self->dart_entrypoint_arguments = nullptr;
  self->main_window = nullptr;
  self->window_control_channel = nullptr;
  self->pending_open_requests = nullptr;
  self->fullscreen = FALSE;
  self->maximized = FALSE;
  self->last_window_width = kDefaultWindowWidth;
  self->last_window_height = kDefaultWindowHeight;
}

MyApplication* my_application_new() {
  // Set the program name to the application ID so GTK and desktop environments
  // match this window with its .desktop entry and dock/taskbar icon.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(
      my_application_get_type(), "application-id", APPLICATION_ID, "flags",
      static_cast<GApplicationFlags>(G_APPLICATION_HANDLES_COMMAND_LINE |
                                     G_APPLICATION_HANDLES_OPEN),
      nullptr));
}
