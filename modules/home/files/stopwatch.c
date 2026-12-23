#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

#define NS_PER_MS 1000000LL
#define NS_PER_TENTH 100000000LL
#define NS_PER_SEC 1000000000LL
#define MAX_GOAL_SEC 359999999LL /* 99999:59:59 */

enum {
  INNER = 42,
  BOX_W = INNER + 2,
  BAR_W = INNER - 6,
};

enum {
  STATE_READY = 0,
  STATE_RUNNING = 1,
  STATE_PAUSED = 2,
  STATE_OVERTIME = 3,
};

typedef struct {
  const char *label;
  uint8_t label_len;
  const char *color;
  uint8_t color_len;
} StateStyle;

static const StateStyle STYLES[] = {
    [STATE_READY] = {"READY", 5, "\033[90m", 5},
    [STATE_RUNNING] = {"RUNNING", 7, "\033[34m", 5},
    [STATE_PAUSED] = {"PAUSED", 6, "\033[33m", 5},
    [STATE_OVERTIME] = {"OVERTIME", 8, "\033[31m", 5},
};

static const char ROW_HEADER[] =
    "\033[34m┌─[ STOPWATCH ]────────────────────────────┐\033[0m";
static const char ROW_BLANK[] =
    "\033[34m│\033[0m                                          \033[34m│\033[0m";
static const char ROW_DIVIDER[] =
    "\033[34m├──────────────────────────────────────────┤\033[0m";
static const char ROW_HINT[] =
    "\033[34m│\033[0m\033[90mspace start/pause  r reset  g goal  q quit\033[0m\033[34m│\033[0m";
static const char ROW_FOOTER[] =
    "\033[34m└──────────────────────────────────────────┘\033[0m";
static const char BAR_FILL[] = "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━";
static const char BAR_EMPTY[] = "╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌";
static const char SPACES[] = "                                          ";

_Static_assert(sizeof(ROW_HEADER) - 1 == 115, "ROW_HEADER byte length");
_Static_assert(sizeof(ROW_BLANK) - 1 == 66, "ROW_BLANK byte length");
_Static_assert(sizeof(ROW_DIVIDER) - 1 == 141, "ROW_DIVIDER byte length");
_Static_assert(sizeof(ROW_HINT) - 1 == 75, "ROW_HINT byte length");
_Static_assert(sizeof(ROW_FOOTER) - 1 == 141, "ROW_FOOTER byte length");
_Static_assert(sizeof(BAR_FILL) - 1 == BAR_W * 3, "BAR_FILL byte length");
_Static_assert(sizeof(BAR_EMPTY) - 1 == BAR_W * 3, "BAR_EMPTY byte length");
_Static_assert(sizeof(SPACES) - 1 == INNER, "SPACES byte length");

typedef struct {
  char *data;
  size_t len;
  size_t cap;
} Buf;

typedef struct {
  bool valid;
  int rows, cols;
  bool has_goal;
  bool editing;
  int64_t tenths;
  int state;
  int time_len;
  int filled;
  bool over;
  int64_t goal_sec;
  int64_t diff_sec;
  char edit_buf[24];
  size_t edit_len;
  const char *err_msg;
} UiCache;

static struct termios orig_termios;
static bool term_raw = false;
static volatile sig_atomic_t got_quit = 0;
static volatile sig_atomic_t got_resize = 0;

static void write_all(int fd, const char *buf, size_t len) {
  while (len > 0) {
    ssize_t w = write(fd, buf, len);
    if (w > 0) {
      buf += (size_t)w;
      len -= (size_t)w;
    } else if (w < 0 && errno == EINTR) {
      continue;
    } else {
      break;
    }
  }
}

static void on_signal(int sig) {
  if (sig == SIGWINCH)
    got_resize = 1;
  else
    got_quit = 1;
}

static void restore_term(void) {
  if (term_raw) {
    tcsetattr(STDIN_FILENO, TCSANOW, &orig_termios);
    term_raw = false;
  }
  static const char seq[] = "\033[?7h\033[?25h\033[?1049l";
  write_all(STDOUT_FILENO, seq, sizeof(seq) - 1);
}

static bool enable_raw(void) {
  if (!isatty(STDIN_FILENO) || !isatty(STDOUT_FILENO))
    return false;
  if (tcgetattr(STDIN_FILENO, &orig_termios) == -1)
    return false;
  struct termios raw = orig_termios;
  raw.c_lflag &= ~(tcflag_t)(ICANON | ECHO);
  raw.c_cc[VMIN] = 1;
  raw.c_cc[VTIME] = 0;
  if (tcsetattr(STDIN_FILENO, TCSANOW, &raw) == -1)
    return false;
  term_raw = true;
  atexit(restore_term);
  static const char seq[] = "\033[?1049h\033[?25l\033[?7l";
  write_all(STDOUT_FILENO, seq, sizeof(seq) - 1);
  return true;
}

static int64_t now_ns(void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (int64_t)ts.tv_sec * NS_PER_SEC + ts.tv_nsec;
}

static inline bool is_space(char c) {
  unsigned int u = (unsigned char)c;
  return u == ' ' || (u - '\t') <= 4U;
}

static inline bool is_digit(char c) {
  return ((unsigned int)(unsigned char)c - '0') <= 9U;
}

static inline bool is_alnum(char c) {
  unsigned int u = (unsigned char)c;
  return (u - '0') <= 9U || ((u | 32U) - 'a') <= 25U;
}

static bool scan_u64(const char **sp, int64_t *out) {
  const char *p = *sp;
  if (!is_digit(*p))
    return false;
  int64_t v = 0;
  while (is_digit(*p)) {
    int d = *p - '0';
    if (v > (MAX_GOAL_SEC - d) / 10)
      return false;
    v = v * 10 + d;
    p++;
  }
  *sp = p;
  *out = v;
  return true;
}

/* Parse goal strings: "25m", "1h30m", "90s", "1:30:00", "25:00", "120" */
static bool parse_duration_ns(const char *s, int64_t *out_ns) {
  while (is_space(*s))
    s++;
  if (*s == '\0') {
    *out_ns = 0;
    return true;
  }

  if (strchr(s, ':')) {
    int64_t parts[3] = {0, 0, 0};
    int n = 0;
    const char *p = s;
    for (;;) {
      if (n >= 3 || !scan_u64(&p, &parts[n]))
        return false;
      n++;
      if (*p == ':') {
        p++;
        continue;
      }
      break;
    }
    while (is_space(*p))
      p++;
    if (*p != '\0' || n < 2)
      return false;
    int64_t secs = (n == 3) ? (parts[0] * 3600 + parts[1] * 60 + parts[2])
                            : (parts[0] * 60 + parts[1]);
    if (secs > MAX_GOAL_SEC)
      return false;
    *out_ns = secs * NS_PER_SEC;
    return true;
  }

  int64_t total_sec = 0;
  bool got_any = false;
  const char *p = s;
  while (*p) {
    while (is_space(*p))
      p++;
    if (!*p)
      break;
    int64_t val = 0;
    if (!scan_u64(&p, &val))
      return false;
    got_any = true;
    while (is_space(*p))
      p++;
    int64_t mult = 1;
    unsigned int u = (unsigned int)(unsigned char)*p | 32U;
    if (u == 'h') {
      mult = 3600;
      p++;
    } else if (u == 'm') {
      mult = 60;
      p++;
    } else if (u == 's') {
      mult = 1;
      p++;
    } else if (*p != '\0') {
      return false;
    }
    if (val > (MAX_GOAL_SEC - total_sec) / mult)
      return false;
    total_sec += val * mult;
  }
  if (!got_any)
    return false;
  *out_ns = total_sec * NS_PER_SEC;
  return true;
}

static inline void buf_put(Buf *b, const void *src, size_t n) {
  if (b->len + n <= b->cap) {
    memcpy(b->data + b->len, src, n);
    b->len += n;
  }
}

#define BUF_LIT(b, lit) buf_put((b), (lit), sizeof(lit) - 1)

static inline void buf_ch(Buf *b, char c) {
  if (b->len < b->cap)
    b->data[b->len++] = c;
}

static void buf_uint(Buf *b, unsigned int v) {
  char tmp[12];
  size_t n = 0;
  do {
    tmp[n++] = (char)('0' + (v % 10));
    v /= 10;
  } while (v > 0);
  while (n > 0)
    buf_ch(b, tmp[--n]);
}

static void buf_cup(Buf *b, int row, int col) {
  BUF_LIT(b, "\033[");
  buf_uint(b, (unsigned int)row);
  buf_ch(b, ';');
  buf_uint(b, (unsigned int)col);
  buf_ch(b, 'H');
}

static inline void buf_spaces(Buf *b, int n) {
  if (n > 0)
    buf_put(b, SPACES, (size_t)(n > INNER ? INNER : n));
}

static size_t fmt_hms(int64_t total_s, int tenths, char *out) {
  if (total_s < 0)
    total_s = 0;
  int64_t h = total_s / 3600;
  int rem = (int)(total_s % 3600);
  int m = rem / 60;
  int s = rem % 60;

  size_t pos = 0;
  if (h < 100) {
    out[pos++] = (char)('0' + (h / 10));
    out[pos++] = (char)('0' + (h % 10));
  } else {
    char tmp[20];
    int n = 0;
    while (h > 0) {
      tmp[n++] = (char)('0' + (h % 10));
      h /= 10;
    }
    while (n > 0)
      out[pos++] = tmp[--n];
  }
  out[pos++] = ':';
  out[pos++] = (char)('0' + (m / 10));
  out[pos++] = (char)('0' + (m % 10));
  out[pos++] = ':';
  out[pos++] = (char)('0' + (s / 10));
  out[pos++] = (char)('0' + (s % 10));
  if (tenths >= 0) {
    out[pos++] = '.';
    out[pos++] = (char)('0' + tenths);
  }
  out[pos] = '\0';
  return pos;
}

static void get_term_size(int *rows, int *cols) {
  struct winsize ws;
  if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0 && ws.ws_col > 0 &&
      ws.ws_row > 0) {
    *rows = ws.ws_row;
    *cols = ws.ws_col;
  } else {
    *rows = 24;
    *cols = 80;
  }
}

static void emit_time_interior(Buf *b, const char *time_str, int time_len,
                               int state) {
  const StateStyle *st = &STYLES[state];
  int tlen = time_len + 3 + st->label_len;
  int pad_l = (INNER - tlen) / 2;
  if (pad_l < 0)
    pad_l = 0;
  int pad_r = INNER - tlen - pad_l;
  if (pad_r < 0)
    pad_r = 0;

  buf_spaces(b, pad_l);
  BUF_LIT(b, "\033[1;37m");
  buf_put(b, time_str, (size_t)time_len);
  BUF_LIT(b, "\033[0m   ");
  buf_put(b, st->color, st->color_len);
  buf_put(b, st->label, st->label_len);
  BUF_LIT(b, "\033[0m");
  buf_spaces(b, pad_r);
}

static void emit_bar(Buf *b, int filled, bool over) {
  if (filled > 0) {
    buf_put(b, over ? "\033[31m" : "\033[34m", 5);
    buf_put(b, BAR_FILL, (size_t)filled * 3);
  }
  if (filled < BAR_W) {
    BUF_LIT(b, "\033[90m");
    buf_put(b, BAR_EMPTY, (size_t)(BAR_W - filled) * 3);
  }
  BUF_LIT(b, "\033[0m");
}

static void emit_goal_interior(Buf *b, int64_t goal_sec, int64_t diff_sec,
                               bool over) {
  char goal_str[24], diff_str[24];
  int glen = (int)fmt_hms(goal_sec, -1, goal_str);
  int dlen = (int)fmt_hms(diff_sec, -1, diff_str);
  int gl = 14 + glen + dlen;
  int gp_l = (INNER - gl) / 2;
  if (gp_l < 0)
    gp_l = 0;
  int gp_r = INNER - gl - gp_l;
  if (gp_r < 0)
    gp_r = 0;

  buf_spaces(b, gp_l);
  BUF_LIT(b, "\033[90mgoal \033[0m");
  buf_put(b, goal_str, (size_t)glen);
  if (over)
    BUF_LIT(b, "   \033[31mover +");
  else
    BUF_LIT(b, "   \033[36mleft -");
  buf_put(b, diff_str, (size_t)dlen);
  BUF_LIT(b, "\033[0m");
  buf_spaces(b, gp_r);
}

static void emit_edit_interior(Buf *b, const char *edit_buf, size_t edit_len,
                               const char *err_msg) {
  BUF_LIT(b, "\033[36mgoal: ");
  buf_put(b, edit_buf, edit_len);
  buf_ch(b, '_');
  int used = 7 + (int)edit_len;
  if (err_msg) {
    size_t elen = strlen(err_msg);
    BUF_LIT(b, " (");
    buf_put(b, err_msg, elen);
    buf_ch(b, ')');
    used += 3 + (int)elen;
  }
  BUF_LIT(b, "\033[0m");
  buf_spaces(b, (INNER - 2) - used);
}

static void render(UiCache *c, int rows, int cols, int64_t elapsed_ns,
                   int64_t goal_ns, bool running, bool editing,
                   const char *edit_buf, size_t edit_len,
                   const char *err_msg) {
  if (elapsed_ns < 0)
    elapsed_ns = 0;

  bool has_goal = goal_ns > 0;
  int box_h = (has_goal ? 9 : 7) + (editing ? 1 : 0);
  int top = (rows - box_h) / 2;
  int left = (cols - BOX_W) / 2;
  if (top < 1)
    top = 1;
  if (left < 1)
    left = 1;

  int64_t tenths_total = elapsed_ns / NS_PER_TENTH;
  int state = STATE_READY;
  if (running)
    state = (has_goal && elapsed_ns >= goal_ns) ? STATE_OVERTIME : STATE_RUNNING;
  else if (elapsed_ns > 0)
    state = STATE_PAUSED;

  int filled = 0;
  bool over = false;
  int64_t goal_sec = 0;
  int64_t diff_sec = 0;
  if (has_goal) {
    int64_t elapsed_ms = elapsed_ns / NS_PER_MS;
    int64_t goal_ms = goal_ns / NS_PER_MS;
    over = elapsed_ns >= goal_ns;
    filled = over ? BAR_W
                  : (int)((elapsed_ms * (2 * BAR_W) + goal_ms) / (2 * goal_ms));
    goal_sec = goal_ns / NS_PER_SEC;
    diff_sec = (over ? (elapsed_ms - goal_ms) : (goal_ms - elapsed_ms)) / 1000;
  }

  bool full = !c->valid || rows != c->rows || cols != c->cols ||
              has_goal != c->has_goal || editing != c->editing;

  char raw[4096];
  Buf b = {.data = raw, .len = 0, .cap = sizeof(raw)};

  if (full) {
    BUF_LIT(&b, "\033[?2026h\033[2J");

    int r = top;
    buf_cup(&b, r++, left);
    BUF_LIT(&b, ROW_HEADER);

    buf_cup(&b, r++, left);
    BUF_LIT(&b, ROW_BLANK);

    char time_str[24];
    int time_len =
        (int)fmt_hms(tenths_total / 10, (int)(tenths_total % 10), time_str);
    buf_cup(&b, r++, left);
    BUF_LIT(&b, "\033[34m│\033[0m");
    emit_time_interior(&b, time_str, time_len, state);
    BUF_LIT(&b, "\033[34m│\033[0m");
    c->time_len = time_len;

    buf_cup(&b, r++, left);
    BUF_LIT(&b, ROW_BLANK);

    if (has_goal) {
      buf_cup(&b, r++, left);
      BUF_LIT(&b, "\033[34m│\033[0m   ");
      emit_bar(&b, filled, over);
      BUF_LIT(&b, "   \033[34m│\033[0m");

      buf_cup(&b, r++, left);
      BUF_LIT(&b, "\033[34m│\033[0m");
      emit_goal_interior(&b, goal_sec, diff_sec, over);
      BUF_LIT(&b, "\033[34m│\033[0m");
    }

    if (editing) {
      buf_cup(&b, r++, left);
      BUF_LIT(&b, "\033[34m│\033[0m  ");
      emit_edit_interior(&b, edit_buf, edit_len, err_msg);
      BUF_LIT(&b, "\033[34m│\033[0m");
    }

    buf_cup(&b, r++, left);
    BUF_LIT(&b, ROW_DIVIDER);

    buf_cup(&b, r++, left);
    BUF_LIT(&b, ROW_HINT);

    buf_cup(&b, r, left);
    BUF_LIT(&b, ROW_FOOTER);

    BUF_LIT(&b, "\033[?2026l");
  } else {
    bool time_dirty = tenths_total != c->tenths || state != c->state;
    bool bar_dirty = has_goal && (filled != c->filled || over != c->over);
    bool goal_dirty = has_goal && (goal_sec != c->goal_sec ||
                                   diff_sec != c->diff_sec || over != c->over);
    bool edit_dirty =
        editing && (err_msg != c->err_msg || edit_len != c->edit_len ||
                    memcmp(edit_buf, c->edit_buf, edit_len) != 0);

    int dirty_rows =
        (int)time_dirty + (int)bar_dirty + (int)goal_dirty + (int)edit_dirty;
    if (dirty_rows == 0)
      return;

    if (dirty_rows > 1)
      BUF_LIT(&b, "\033[?2026h");

    if (time_dirty) {
      char time_str[24];
      int time_len =
          (int)fmt_hms(tenths_total / 10, (int)(tenths_total % 10), time_str);
      if (state == c->state && time_len == c->time_len) {
        int tlen = time_len + 3 + STYLES[state].label_len;
        int pad_l = (INNER - tlen) / 2;
        if (pad_l < 0)
          pad_l = 0;
        buf_cup(&b, top + 2, left + 1 + pad_l);
        BUF_LIT(&b, "\033[1;37m");
        buf_put(&b, time_str, (size_t)time_len);
        BUF_LIT(&b, "\033[0m");
      } else {
        buf_cup(&b, top + 2, left + 1);
        emit_time_interior(&b, time_str, time_len, state);
        c->time_len = time_len;
      }
    }

    if (bar_dirty) {
      buf_cup(&b, top + 4, left + 4);
      emit_bar(&b, filled, over);
    }

    if (goal_dirty) {
      buf_cup(&b, top + 5, left + 1);
      emit_goal_interior(&b, goal_sec, diff_sec, over);
    }

    if (edit_dirty) {
      int edit_row = top + (has_goal ? 6 : 4);
      buf_cup(&b, edit_row, left + 3);
      emit_edit_interior(&b, edit_buf, edit_len, err_msg);
    }

    if (dirty_rows > 1)
      BUF_LIT(&b, "\033[?2026l");
  }

  write_all(STDOUT_FILENO, b.data, b.len);

  c->valid = true;
  c->rows = rows;
  c->cols = cols;
  c->has_goal = has_goal;
  c->editing = editing;
  c->tenths = tenths_total;
  c->state = state;
  c->filled = filled;
  c->over = over;
  c->goal_sec = goal_sec;
  c->diff_sec = diff_sec;
  if (editing) {
    memcpy(c->edit_buf, edit_buf, edit_len + 1);
    c->edit_len = edit_len;
    c->err_msg = err_msg;
  }
}

static int next_timeout_ms(int64_t elapsed_ns, int64_t goal_ns) {
  int64_t rem_ns = NS_PER_TENTH - (elapsed_ns % NS_PER_TENTH);
  if (goal_ns > 0 && elapsed_ns < goal_ns) {
    int64_t elapsed_ms = elapsed_ns / NS_PER_MS;
    int64_t goal_ms = goal_ns / NS_PER_MS;
    int filled = (int)((elapsed_ms * (2 * BAR_W) + goal_ms) / (2 * goal_ms));
    int64_t next_bar_ms = ((2LL * filled + 1) * goal_ms + (2 * BAR_W - 1)) /
                          (2 * BAR_W);
    int64_t bar_rem_ns = next_bar_ms * NS_PER_MS - elapsed_ns;
    if (bar_rem_ns > 0 && bar_rem_ns < rem_ns)
      rem_ns = bar_rem_ns;
  }
  int ms = (int)((rem_ns + (NS_PER_MS - 1)) / NS_PER_MS);
  return ms < 1 ? 1 : ms;
}

int main(int argc, char **argv) {
  int64_t goal_ns = 0;
  if (argc >= 2) {
    if (strcmp(argv[1], "-h") == 0 || strcmp(argv[1], "--help") == 0) {
      static const char help[] =
          "Usage: stopwatch [GOAL]\n"
          "  GOAL examples: 25m, 1h30m, 90s, 1:30:00, 10:00\n"
          "Keys: space/s start/pause, r reset, g set/clear goal, q quit\n";
      write_all(STDOUT_FILENO, help, sizeof(help) - 1);
      return 0;
    }
    if (!parse_duration_ns(argv[1], &goal_ns)) {
      static const char pre[] = "Invalid goal duration: ";
      write_all(STDERR_FILENO, pre, sizeof(pre) - 1);
      write_all(STDERR_FILENO, argv[1], strlen(argv[1]));
      write_all(STDERR_FILENO, "\n", 1);
      return 1;
    }
  }

  struct sigaction sa;
  memset(&sa, 0, sizeof(sa));
  sa.sa_handler = on_signal;
  sigemptyset(&sa.sa_mask);
  sigaction(SIGINT, &sa, NULL);
  sigaction(SIGTERM, &sa, NULL);
  sigaction(SIGHUP, &sa, NULL);
  sigaction(SIGWINCH, &sa, NULL);

  if (!enable_raw()) {
    static const char err[] = "stopwatch requires an interactive terminal\n";
    write_all(STDERR_FILENO, err, sizeof(err) - 1);
    return 1;
  }

  int rows = 24, cols = 80;
  get_term_size(&rows, &cols);

  UiCache cache;
  memset(&cache, 0, sizeof(cache));

  bool running = false;
  int64_t acc_ns = 0;
  int64_t start_ns = 0;

  bool editing = false;
  char edit_buf[24] = "";
  size_t edit_len = 0;
  const char *err_msg = NULL;

  render(&cache, rows, cols, 0, goal_ns, false, false, edit_buf, 0, NULL);

  int64_t elapsed_ns = 0;
  struct pollfd pfd = {.fd = STDIN_FILENO, .events = POLLIN};
  while (!got_quit) {
    int timeout = running ? next_timeout_ms(elapsed_ns, goal_ns) : -1;

    pfd.revents = 0;
    int pr = poll(&pfd, 1, timeout);
    if (got_quit)
      break;

    int64_t now = now_ns();

    if (got_resize) {
      got_resize = 0;
      get_term_size(&rows, &cols);
      cache.valid = false;
    }

    if (pr > 0) {
      if (pfd.revents & POLLIN) {
        char ibuf[64];
        ssize_t n = read(STDIN_FILENO, ibuf, sizeof(ibuf));
        if (n == 0 || (n < 0 && errno != EINTR && errno != EAGAIN))
          break;

        bool quit_key = false;
        for (ssize_t i = 0; i < n; i++) {
          char ch = ibuf[i];
          if (ch == 27) {
            if (i + 1 < n && (ibuf[i + 1] == '[' || ibuf[i + 1] == 'O')) {
              i += 2;
              while (i < n && (unsigned char)ibuf[i] >= 0x20 &&
                     (unsigned char)ibuf[i] <= 0x3f)
                i++;
              continue;
            }
            if (editing) {
              editing = false;
              edit_buf[0] = '\0';
              edit_len = 0;
              err_msg = NULL;
            }
            continue;
          }

          if (editing) {
            err_msg = NULL;
            if (ch == '\r' || ch == '\n') {
              int64_t parsed = 0;
              if (parse_duration_ns(edit_buf, &parsed)) {
                goal_ns = parsed;
                editing = false;
                edit_buf[0] = '\0';
                edit_len = 0;
              } else {
                err_msg = "invalid";
              }
            } else if (ch == 127 || ch == 8) {
              if (edit_len > 0)
                edit_buf[--edit_len] = '\0';
            } else if (ch == 21) { /* Ctrl+U */
              edit_buf[0] = '\0';
              edit_len = 0;
            } else if (edit_len + 1 < sizeof(edit_buf) &&
                       (is_alnum(ch) || ch == ':' || ch == ' ')) {
              edit_buf[edit_len++] = ch;
              edit_buf[edit_len] = '\0';
            }
          } else {
            unsigned int lo = (unsigned int)(unsigned char)ch | 32U;
            if (lo == 'q') {
              quit_key = true;
              break;
            } else if (ch == ' ' || lo == 's') {
              if (running) {
                acc_ns += now - start_ns;
                running = false;
              } else {
                start_ns = now;
                running = true;
              }
            } else if (lo == 'r') {
              running = false;
              acc_ns = 0;
              start_ns = 0;
            } else if (lo == 'g') {
              editing = true;
              edit_buf[0] = '\0';
              edit_len = 0;
              err_msg = NULL;
            }
          }
        }
        if (quit_key)
          break;
      } else if (pfd.revents & (POLLHUP | POLLERR | POLLNVAL)) {
        break;
      }
    }

    elapsed_ns = running ? (acc_ns + (now - start_ns)) : acc_ns;
    render(&cache, rows, cols, elapsed_ns, goal_ns, running, editing, edit_buf,
           edit_len, err_msg);
  }

  return 0;
}
