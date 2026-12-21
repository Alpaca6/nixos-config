#include <ctype.h>
#include <gtk-layer-shell/gtk-layer-shell.h>
#include <gtk/gtk.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
  GtkWidget *win;
  gboolean dragging;
  double start_x, start_y;
  double cur_x, cur_y;
  double last_x, last_y, last_w, last_h;
  double r, g, b;
} Surface;

static GHashTable *surfaces = NULL;

static void load_primary_color(Surface *s) {
  /* Fallback accent color */
  s->r = 0.69;
  s->g = 0.77;
  s->b = 1.0;

  const char *home = g_get_home_dir();
  if (!home)
    return;

  gchar *path = g_build_filename(home, ".config", "waybar", "colors.css", NULL);
  FILE *f = fopen(path, "r");
  g_free(path);
  if (!f)
    return;

  char line[256];
  while (fgets(line, sizeof(line), f)) {
    char *p = strstr(line, "@define-color primary ");
    if (!p)
      continue;
    char *hex = strchr(p, '#');
    if (!hex || strlen(hex) < 7)
      continue;
    unsigned int rv, gv, bv;
    if (sscanf(hex + 1, "%02x%02x%02x", &rv, &gv, &bv) == 3) {
      s->r = rv / 255.0;
      s->g = gv / 255.0;
      s->b = bv / 255.0;
      break;
    }
  }
  fclose(f);
}

static void queue_rect(GtkWidget *w, double x, double y, double rw, double rh) {
  int ix = (int)floor(x) - 2;
  int iy = (int)floor(y) - 2;
  int iw = (int)ceil(rw) + 4;
  int ih = (int)ceil(rh) + 4;
  if (iw > 0 && ih > 0)
    gtk_widget_queue_draw_area(w, ix, iy, iw, ih);
}

static gboolean on_draw(GtkWidget *widget, cairo_t *cr, gpointer user_data) {
  Surface *s = (Surface *)user_data;

  cairo_set_operator(cr, CAIRO_OPERATOR_SOURCE);
  cairo_set_source_rgba(cr, 0, 0, 0, 0);
  cairo_paint(cr);

  if (!s->dragging)
    return FALSE;

  double x = fmin(s->start_x, s->cur_x);
  double y = fmin(s->start_y, s->cur_y);
  double w = fabs(s->cur_x - s->start_x);
  double h = fabs(s->cur_y - s->start_y);

  if (w < 1.0 && h < 1.0)
    return FALSE;

  cairo_set_operator(cr, CAIRO_OPERATOR_OVER);
  cairo_set_source_rgba(cr, s->r, s->g, s->b, 0.16);
  cairo_rectangle(cr, floor(x), floor(y), floor(w), floor(h));
  cairo_fill(cr);

  cairo_set_line_width(cr, 1.0);
  cairo_set_source_rgba(cr, s->r, s->g, s->b, 0.85);
  cairo_rectangle(cr, floor(x) + 0.5, floor(y) + 0.5, floor(w), floor(h));
  cairo_stroke(cr);

  return FALSE;
}

static gboolean on_press(GtkWidget *widget, GdkEventButton *ev,
                         gpointer user_data) {
  if (ev->button != 1)
    return FALSE;

  Surface *s = (Surface *)user_data;
  load_primary_color(s);
  s->dragging = TRUE;
  s->start_x = s->cur_x = ev->x;
  s->start_y = s->cur_y = ev->y;
  s->last_x = ev->x;
  s->last_y = ev->y;
  s->last_w = 0;
  s->last_h = 0;
  return TRUE;
}

static gboolean on_motion(GtkWidget *widget, GdkEventMotion *ev,
                          gpointer user_data) {
  Surface *s = (Surface *)user_data;
  if (!s->dragging)
    return FALSE;

  s->cur_x = ev->x;
  s->cur_y = ev->y;

  double x = fmin(s->start_x, s->cur_x);
  double y = fmin(s->start_y, s->cur_y);
  double w = fabs(s->cur_x - s->start_x);
  double h = fabs(s->cur_y - s->start_y);

  queue_rect(widget, s->last_x, s->last_y, s->last_w, s->last_h);
  queue_rect(widget, x, y, w, h);

  s->last_x = x;
  s->last_y = y;
  s->last_w = w;
  s->last_h = h;
  return TRUE;
}

static gboolean on_release(GtkWidget *widget, GdkEventButton *ev,
                           gpointer user_data) {
  if (ev->button != 1)
    return FALSE;

  Surface *s = (Surface *)user_data;
  if (!s->dragging)
    return FALSE;

  s->dragging = FALSE;
  queue_rect(widget, s->last_x, s->last_y, s->last_w, s->last_h);
  s->last_w = 0;
  s->last_h = 0;
  return TRUE;
}

static void free_surface(gpointer data) {
  Surface *s = (Surface *)data;
  if (s->win)
    gtk_widget_destroy(s->win);
  g_free(s);
}

static void add_monitor(GdkDisplay *display, GdkMonitor *monitor) {
  if (g_hash_table_contains(surfaces, monitor))
    return;

  Surface *s = g_new0(Surface, 1);
  s->win = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  load_primary_color(s);

  gtk_layer_init_for_window(GTK_WINDOW(s->win));
  gtk_layer_set_monitor(GTK_WINDOW(s->win), monitor);
  gtk_layer_set_layer(GTK_WINDOW(s->win), GTK_LAYER_SHELL_LAYER_BOTTOM);
  gtk_layer_set_exclusive_zone(GTK_WINDOW(s->win), -1);
  gtk_layer_set_anchor(GTK_WINDOW(s->win), GTK_LAYER_SHELL_EDGE_TOP, TRUE);
  gtk_layer_set_anchor(GTK_WINDOW(s->win), GTK_LAYER_SHELL_EDGE_BOTTOM, TRUE);
  gtk_layer_set_anchor(GTK_WINDOW(s->win), GTK_LAYER_SHELL_EDGE_LEFT, TRUE);
  gtk_layer_set_anchor(GTK_WINDOW(s->win), GTK_LAYER_SHELL_EDGE_RIGHT, TRUE);
  gtk_layer_set_keyboard_mode(GTK_WINDOW(s->win),
                              GTK_LAYER_SHELL_KEYBOARD_MODE_NONE);
  gtk_layer_set_namespace(GTK_WINDOW(s->win), "desktop-marquee");

  GdkScreen *screen = gtk_widget_get_screen(s->win);
  GdkVisual *visual = gdk_screen_get_rgba_visual(screen);
  if (visual)
    gtk_widget_set_visual(s->win, visual);
  gtk_widget_set_app_paintable(s->win, TRUE);

  gtk_widget_add_events(s->win, GDK_BUTTON_PRESS_MASK |
                                    GDK_BUTTON_RELEASE_MASK |
                                    GDK_POINTER_MOTION_MASK);

  g_signal_connect(s->win, "draw", G_CALLBACK(on_draw), s);
  g_signal_connect(s->win, "button-press-event", G_CALLBACK(on_press), s);
  g_signal_connect(s->win, "motion-notify-event", G_CALLBACK(on_motion), s);
  g_signal_connect(s->win, "button-release-event", G_CALLBACK(on_release), s);

  gtk_widget_show_all(s->win);
  g_hash_table_insert(surfaces, monitor, s);
}

static void on_monitor_added(GdkDisplay *display, GdkMonitor *monitor,
                             gpointer user_data) {
  add_monitor(display, monitor);
}

static void on_monitor_removed(GdkDisplay *display, GdkMonitor *monitor,
                               gpointer user_data) {
  g_hash_table_remove(surfaces, monitor);
}

int main(int argc, char **argv) {
  gtk_init(&argc, &argv);

  surfaces = g_hash_table_new_full(g_direct_hash, g_direct_equal, NULL,
                                   free_surface);

  GdkDisplay *display = gdk_display_get_default();
  int n = gdk_display_get_n_monitors(display);
  for (int i = 0; i < n; i++)
    add_monitor(display, gdk_display_get_monitor(display, i));

  g_signal_connect(display, "monitor-added", G_CALLBACK(on_monitor_added),
                   NULL);
  g_signal_connect(display, "monitor-removed", G_CALLBACK(on_monitor_removed),
                   NULL);

  gtk_main();
  g_hash_table_destroy(surfaces);
  return 0;
}
