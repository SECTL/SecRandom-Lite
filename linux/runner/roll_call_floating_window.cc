#include "roll_call_floating_window.h"

#include <pango/pangocairo.h>

#include <algorithm>
#include <cmath>
#include <string>
#include <utility>

namespace {
constexpr int kCornerRadiusBaselinePixels = 24;
constexpr int kCornerRadiusBaselineSize = 100;
constexpr double kClickDragThreshold = 4.0;
constexpr int kMinVisiblePixels = 64;
constexpr const gchar* kWindowName = "rollcall-floating-window";
constexpr const gchar* kPositionGroup = "WindowPlacement";
constexpr const gchar* kPositionXKey = "FloatX";
constexpr const gchar* kPositionYKey = "FloatY";
// UTF-8 for the two-character label "点名".
constexpr const gchar* kRollCallLabel = "\xE7\x82\xB9\xE5\x90\x8D";

std::string ConfigPath() {
  g_autofree gchar* config_dir =
      g_build_filename(g_get_user_config_dir(), "secrandom-lite", nullptr);
  if (g_mkdir_with_parents(config_dir, 0700) != 0) {
    g_warning("Unable to create config directory: %s", config_dir);
  }
  g_autofree gchar* path =
      g_build_filename(config_dir, "window_placement.ini", nullptr);
  return std::string(path);
}

void RoundedRect(cairo_t* cr, double x, double y, double width, double height,
                 double radius) {
  cairo_new_sub_path(cr);
  cairo_arc(cr, x + width - radius, y + radius, radius, -G_PI / 2.0, 0.0);
  cairo_arc(cr, x + width - radius, y + height - radius, radius, 0.0,
            G_PI / 2.0);
  cairo_arc(cr, x + radius, y + height - radius, radius, G_PI / 2.0, G_PI);
  cairo_arc(cr, x + radius, y + radius, radius, G_PI, 3.0 * G_PI / 2.0);
  cairo_close_path(cr);
}

}  // namespace

RollCallFloatingWindow::RollCallFloatingWindow(GtkWindow* main_window)
    : main_window_(main_window) {}

RollCallFloatingWindow::~RollCallFloatingWindow() { Destroy(); }

void RollCallFloatingWindow::SetAppearance(int size, unsigned int color) {
  if (size < 16) {
    size = 16;
  }
  size_ = size;
  color_ = color;
  if (window_ != nullptr) {
    if (drawing_area_ != nullptr) {
      gtk_widget_set_size_request(drawing_area_, size_, size_);
      gtk_widget_queue_draw(drawing_area_);
    }
    gtk_window_resize(window_, size_, size_);
  }
}

bool RollCallFloatingWindow::Show() {
  if (window_ == nullptr && !Create()) {
    return false;
  }
  if (window_ == nullptr) {
    return false;
  }

  if (drawing_area_ != nullptr) {
    gtk_widget_set_size_request(drawing_area_, size_, size_);
  }
  gtk_window_resize(window_, size_, size_);
  gtk_window_set_keep_above(window_, TRUE);
  EnsureOnScreen();
  gtk_window_move(window_, position_x_, position_y_);
  gtk_widget_show_all(GTK_WIDGET(window_));
  // Some window managers ignore the pre-map position request; repeating it
  // after mapping makes the restored/default spot stick.
  gtk_window_move(window_, position_x_, position_y_);
  return true;
}

void RollCallFloatingWindow::Hide() {
  if (window_ != nullptr) {
    gtk_widget_hide(GTK_WIDGET(window_));
  }
}

void RollCallFloatingWindow::Destroy() {
  DisconnectScreenHandlers();
  if (window_ != nullptr) {
    GtkWindow* window = window_;
    window_ = nullptr;
    drawing_area_ = nullptr;
    gtk_widget_destroy(GTK_WIDGET(window));
  }
}

void RollCallFloatingWindow::SetOpenedCallback(Callback callback) {
  opened_callback_ = std::move(callback);
}

bool RollCallFloatingWindow::Create() {
  window_ = GTK_WINDOW(gtk_window_new(GTK_WINDOW_TOPLEVEL));
  gtk_widget_set_name(GTK_WIDGET(window_), kWindowName);
  gtk_window_set_title(window_, kRollCallLabel);
  gtk_window_set_decorated(window_, FALSE);
  gtk_window_set_resizable(window_, FALSE);
  gtk_window_set_skip_taskbar_hint(window_, TRUE);
  gtk_window_set_skip_pager_hint(window_, TRUE);
  gtk_window_set_accept_focus(window_, FALSE);
  gtk_window_set_focus_on_map(window_, FALSE);
  gtk_window_set_type_hint(window_, GDK_WINDOW_TYPE_HINT_UTILITY);
  gtk_window_set_keep_above(window_, TRUE);
  gtk_window_set_default_size(window_, size_, size_);

  GdkDisplay* display = gdk_display_get_default();
  if (display != nullptr) {
    G_GNUC_BEGIN_IGNORE_DEPRECATIONS
    GdkScreen* screen = gdk_display_get_default_screen(display);
    GdkVisual* visual =
        screen != nullptr ? gdk_screen_get_rgba_visual(screen) : nullptr;
    const gboolean composited =
        screen != nullptr ? gdk_screen_is_composited(screen) : FALSE;
    G_GNUC_END_IGNORE_DEPRECATIONS
    if (visual != nullptr && composited) {
      gtk_widget_set_visual(GTK_WIDGET(window_), visual);
      has_rgba_ = true;
    }
    if (screen != nullptr) {
      screen_ = screen;
      monitors_changed_handler_ = g_signal_connect(
          screen, "monitors-changed", G_CALLBACK(OnScreenChanged), this);
      size_changed_handler_ = g_signal_connect(
          screen, "size-changed", G_CALLBACK(OnScreenChanged), this);
    }
  }

  gtk_widget_set_app_paintable(GTK_WIDGET(window_), TRUE);
  if (has_rgba_) {
    G_GNUC_BEGIN_IGNORE_DEPRECATIONS
    GtkCssProvider* provider = gtk_css_provider_new();
    g_autoptr(GError) css_error = nullptr;
    if (!gtk_css_provider_load_from_data(
            provider,
            "#rollcall-floating-window { background-color: transparent; "
            "background-image: none; border: none; box-shadow: none; }",
            -1, &css_error)) {
      g_warning("Unable to style floating window: %s",
                css_error != nullptr ? css_error->message : "unknown error");
    }
    gtk_style_context_add_provider(
        gtk_widget_get_style_context(GTK_WIDGET(window_)),
        GTK_STYLE_PROVIDER(provider),
        GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
    G_GNUC_END_IGNORE_DEPRECATIONS
    g_object_unref(provider);
  }

  drawing_area_ = gtk_drawing_area_new();
  gtk_widget_set_size_request(drawing_area_, size_, size_);
  gtk_widget_add_events(drawing_area_,
                        GDK_BUTTON_PRESS_MASK | GDK_BUTTON_RELEASE_MASK |
                            GDK_BUTTON1_MOTION_MASK | GDK_POINTER_MOTION_MASK);
  g_signal_connect(drawing_area_, "draw", G_CALLBACK(OnDraw), this);
  g_signal_connect(drawing_area_, "button-press-event",
                   G_CALLBACK(OnButtonPress), this);
  g_signal_connect(drawing_area_, "motion-notify-event", G_CALLBACK(OnMotion),
                   this);
  g_signal_connect(drawing_area_, "button-release-event",
                   G_CALLBACK(OnButtonRelease), this);
  g_signal_connect(window_, "delete-event", G_CALLBACK(OnDeleteEvent), this);
  g_signal_connect(window_, "destroy", G_CALLBACK(OnWindowDestroyed), this);
  gtk_container_add(GTK_CONTAINER(window_), drawing_area_);

  int x = 0;
  int y = 0;
  bool placed = false;
  int saved_x = 0;
  int saved_y = 0;
  if (LoadPosition(&saved_x, &saved_y) && IsUsablePoint(saved_x, saved_y)) {
    x = saved_x;
    y = saved_y;
    placed = true;
  } else if (main_window_ != nullptr) {
    gint main_x = 0;
    gint main_y = 0;
    gint main_width = 0;
    gtk_window_get_position(main_window_, &main_x, &main_y);
    gtk_window_get_size(main_window_, &main_width, nullptr);
    if (main_width <= 0) {
      main_width = size_;
    }
    x = main_x + main_width - size_ - 24;
    y = main_y + 24;
    placed = true;
  }
  if (!placed) {
    x = 0;
    y = 0;
  }
  position_x_ = x;
  position_y_ = y;

  // Realize before moving so the position request reaches the window manager
  // together with the initial map request.
  gtk_widget_realize(GTK_WIDGET(window_));
  gtk_window_move(window_, position_x_, position_y_);
  return true;
}

void RollCallFloatingWindow::Draw(cairo_t* cr) {
  const int red = (color_ >> 16) & 255;
  const int green = (color_ >> 8) & 255;
  const int blue = color_ & 255;

  cairo_set_operator(cr, CAIRO_OPERATOR_SOURCE);
  cairo_set_source_rgba(cr, 0.0, 0.0, 0.0, 0.0);
  cairo_paint(cr);
  cairo_set_operator(cr, CAIRO_OPERATOR_OVER);

  if (has_rgba_) {
    const double radius =
        size_ * static_cast<double>(kCornerRadiusBaselinePixels) /
        kCornerRadiusBaselineSize;
    RoundedRect(cr, 0.0, 0.0, size_, size_, radius);
    cairo_set_source_rgb(cr, red / 255.0, green / 255.0, blue / 255.0);
    cairo_fill(cr);
  } else {
    cairo_set_source_rgb(cr, red / 255.0, green / 255.0, blue / 255.0);
    cairo_rectangle(cr, 0.0, 0.0, size_, size_);
    cairo_fill(cr);
  }

  auto linear = [](int value) {
    const double component = value / 255.0;
    return component <= 0.03928
               ? component / 12.92
               : std::pow((component + 0.055) / 1.055, 2.4);
  };
  const double luminance =
      0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue);
  if (luminance > 0.4) {
    cairo_set_source_rgb(cr, 35.0 / 255.0, 35.0 / 255.0, 35.0 / 255.0);
  } else {
    cairo_set_source_rgb(cr, 1.0, 1.0, 1.0);
  }

  PangoLayout* layout = pango_cairo_create_layout(cr);
  PangoFontDescription* font = pango_font_description_new();
  pango_font_description_set_family(font, "Sans");
  pango_font_description_set_weight(font, PANGO_WEIGHT_MEDIUM);
  pango_font_description_set_absolute_size(font,
                                           (size_ / 3.0) * PANGO_SCALE);
  pango_layout_set_font_description(layout, font);
  pango_layout_set_text(layout, kRollCallLabel, -1);
  int text_width = 0;
  int text_height = 0;
  pango_layout_get_pixel_size(layout, &text_width, &text_height);
  cairo_move_to(cr, (size_ - text_width) / 2.0,
                (size_ - text_height) / 2.0);
  pango_cairo_show_layout(cr, layout);
  pango_font_description_free(font);
  g_object_unref(layout);
}

void RollCallFloatingWindow::ActivateMainWindow() {
  if (main_window_ == nullptr) {
    return;
  }
  gtk_widget_show(GTK_WIDGET(main_window_));
  gtk_window_deiconify(main_window_);
  gtk_window_present(main_window_);
}

bool RollCallFloatingWindow::IsUsablePoint(int x, int y) const {
  GdkDisplay* display = gdk_display_get_default();
  if (display == nullptr || size_ <= 0) {
    return false;
  }
  const int required = std::min(kMinVisiblePixels, size_);
  const int monitor_count = gdk_display_get_n_monitors(display);
  for (int i = 0; i < monitor_count; ++i) {
    GdkMonitor* monitor = gdk_display_get_monitor(display, i);
    if (monitor == nullptr) {
      continue;
    }
    GdkRectangle work_area{};
    gdk_monitor_get_workarea(monitor, &work_area);
    const int overlap_x =
        std::min(x + size_, work_area.x + work_area.width) -
        std::max(x, work_area.x);
    const int overlap_y =
        std::min(y + size_, work_area.y + work_area.height) -
        std::max(y, work_area.y);
    if (overlap_x >= required && overlap_y >= required) {
      return true;
    }
  }
  return false;
}

void RollCallFloatingWindow::EnsureOnScreen() {
  if (window_ == nullptr) {
    return;
  }
  if (IsUsablePoint(position_x_, position_y_)) {
    return;
  }

  GdkDisplay* display = gdk_display_get_default();
  if (display == nullptr) {
    return;
  }
  GdkMonitor* monitor = gdk_display_get_primary_monitor(display);
  if (monitor == nullptr && gdk_display_get_n_monitors(display) > 0) {
    monitor = gdk_display_get_monitor(display, 0);
  }
  if (monitor == nullptr) {
    return;
  }
  GdkRectangle work_area{};
  gdk_monitor_get_workarea(monitor, &work_area);
  constexpr int kMargin = 8;
  position_x_ = work_area.x + kMargin;
  position_y_ = work_area.y + kMargin;
  gtk_window_move(window_, position_x_, position_y_);
}

void RollCallFloatingWindow::DisconnectScreenHandlers() {
  if (screen_ == nullptr) {
    return;
  }
  if (monitors_changed_handler_ != 0) {
    g_signal_handler_disconnect(screen_, monitors_changed_handler_);
    monitors_changed_handler_ = 0;
  }
  if (size_changed_handler_ != 0) {
    g_signal_handler_disconnect(screen_, size_changed_handler_);
    size_changed_handler_ = 0;
  }
  screen_ = nullptr;
}

bool RollCallFloatingWindow::LoadPosition(int* x, int* y) const {
  g_autoptr(GKeyFile) key_file = g_key_file_new();
  const std::string path = ConfigPath();
  if (!g_key_file_load_from_file(key_file, path.c_str(), G_KEY_FILE_NONE,
                                 nullptr)) {
    return false;
  }
  g_autoptr(GError) error = nullptr;
  const int stored_x =
      g_key_file_get_integer(key_file, kPositionGroup, kPositionXKey, &error);
  if (error != nullptr) {
    return false;
  }
  g_clear_error(&error);
  const int stored_y =
      g_key_file_get_integer(key_file, kPositionGroup, kPositionYKey, &error);
  if (error != nullptr) {
    return false;
  }
  *x = stored_x;
  *y = stored_y;
  return true;
}

void RollCallFloatingWindow::SavePosition(int x, int y) const {
  g_autoptr(GKeyFile) key_file = g_key_file_new();
  const std::string path = ConfigPath();
  g_key_file_load_from_file(key_file, path.c_str(), G_KEY_FILE_KEEP_COMMENTS,
                            nullptr);
  g_key_file_set_integer(key_file, kPositionGroup, kPositionXKey, x);
  g_key_file_set_integer(key_file, kPositionGroup, kPositionYKey, y);
  g_autoptr(GError) error = nullptr;
  if (!g_key_file_save_to_file(key_file, path.c_str(), &error)) {
    g_warning("Unable to save floating window position: %s", error->message);
  }
}

gboolean RollCallFloatingWindow::OnDraw(GtkWidget*, cairo_t* cr,
                                        gpointer user_data) {
  auto* self = static_cast<RollCallFloatingWindow*>(user_data);
  self->Draw(cr);
  return TRUE;
}

gboolean RollCallFloatingWindow::OnButtonPress(GtkWidget*, GdkEvent* event,
                                               gpointer user_data) {
  auto* self = static_cast<RollCallFloatingWindow*>(user_data);
  auto* button_event = reinterpret_cast<GdkEventButton*>(event);
  if (button_event->button != 1 || self->window_ == nullptr) {
    return FALSE;
  }
  gint window_x = self->position_x_;
  gint window_y = self->position_y_;
  gtk_window_get_position(self->window_, &window_x, &window_y);
  self->position_x_ = window_x;
  self->position_y_ = window_y;
  self->drag_offset_x_ = button_event->x_root - window_x;
  self->drag_offset_y_ = button_event->y_root - window_y;
  self->press_x_ = button_event->x_root;
  self->press_y_ = button_event->y_root;
  self->dragging_ = true;
  self->moved_ = false;
  return TRUE;
}

gboolean RollCallFloatingWindow::OnMotion(GtkWidget*, GdkEvent* event,
                                          gpointer user_data) {
  auto* self = static_cast<RollCallFloatingWindow*>(user_data);
  auto* motion_event = reinterpret_cast<GdkEventMotion*>(event);
  if (!self->dragging_ || self->window_ == nullptr ||
      (motion_event->state & GDK_BUTTON1_MASK) == 0) {
    return FALSE;
  }
  if (!self->moved_) {
    const double dx = std::abs(motion_event->x_root - self->press_x_);
    const double dy = std::abs(motion_event->y_root - self->press_y_);
    if (dx <= kClickDragThreshold && dy <= kClickDragThreshold) {
      return TRUE;
    }
    self->moved_ = true;
  }
  self->position_x_ = static_cast<int>(
      std::lround(motion_event->x_root - self->drag_offset_x_));
  self->position_y_ = static_cast<int>(
      std::lround(motion_event->y_root - self->drag_offset_y_));
  gtk_window_move(self->window_, self->position_x_, self->position_y_);
  return TRUE;
}

gboolean RollCallFloatingWindow::OnButtonRelease(GtkWidget*, GdkEvent* event,
                                                 gpointer user_data) {
  auto* self = static_cast<RollCallFloatingWindow*>(user_data);
  auto* button_event = reinterpret_cast<GdkEventButton*>(event);
  if (!self->dragging_ || button_event->button != 1) {
    return FALSE;
  }
  self->dragging_ = false;
  if (!self->moved_) {
    self->ActivateMainWindow();
    if (self->opened_callback_) {
      self->opened_callback_();
    }
  } else {
    self->SavePosition(self->position_x_, self->position_y_);
  }
  return TRUE;
}

gboolean RollCallFloatingWindow::OnDeleteEvent(GtkWidget*, GdkEvent*,
                                               gpointer user_data) {
  auto* self = static_cast<RollCallFloatingWindow*>(user_data);
  self->Hide();
  return TRUE;
}

void RollCallFloatingWindow::OnWindowDestroyed(GtkWidget*, gpointer user_data) {
  auto* self = static_cast<RollCallFloatingWindow*>(user_data);
  self->DisconnectScreenHandlers();
  self->window_ = nullptr;
  self->drawing_area_ = nullptr;
}

void RollCallFloatingWindow::OnScreenChanged(GdkScreen*, gpointer user_data) {
  auto* self = static_cast<RollCallFloatingWindow*>(user_data);
  self->EnsureOnScreen();
}
