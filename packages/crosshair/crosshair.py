#!/usr/bin/env python3
"""
Click-through crosshair overlay for Wayland compositors with wlr-layer-shell, with an
optional tray icon (StatusNotifierItem). Focus filtering needs niri; the right-click
modes need read access to /dev/input.

The first `crosshair` started is the overlay. Running `crosshair ...` again while it is
up changes the running overlay instead of starting a second one.

Crosshair source (pick ONE):
  built-in shape : --style / --size / --thickness / --gap / --color / --dot / --no-outline
  custom image   : --image PATH [--image-size PX]

Visibility rules (combined with AND):
  --focus-app REGEX      only while the focused window's app-id matches
                         (default: '^org.vinegarhq.Sober$')
  --focus-title REGEX    only while the focused window's title matches
  --any-window           show regardless of the focused window
  --hold-right-click     only while the right mouse button is held
  --not-hold-right-click only while the right mouse button is NOT held

Shared: --opacity, --offset-x, --offset-y

Profiles live in $XDG_CONFIG_HOME/crosshair/profiles.toml, one table per profile using
the long option names without dashes, e.g.
    [profiles.sniper]
    style = "dot"
    size = 6
    color = "#ff0044"
Settings stack, lowest first: the command line the overlay was started with, the active
profile, then changes made while running (tray, or `crosshair --OPTION`). Switching
profile drops those changes. On/off, the profile and the changes survive restarts.

Examples:
  crosshair --style cross --size 14 --gap 5 --color '#ff0044'
  crosshair --tray --image ~/xhair.png --image-size 48 --hold-right-click
  crosshair --style dot           # while running: change the running overlay
  crosshair --profile sniper      # while running: switch profile
  crosshair --toggle              # while running: on/off (e.g. from a niri bind)
"""
import argparse
import io
import json
import math
import os
import re
import sys
import tomllib

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
gi.require_version("Gtk4LayerShell", "1.0")
from gi.repository import Gdk, Gio, GLib, Gtk  # noqa: E402
from gi.repository import Gtk4LayerShell as LayerShell  # noqa: E402

import cairo  # noqa: E402

APP_ID = "dev.local.crosshair"
DEFAULT_FOCUS_APP = "^org.vinegarhq.Sober$"

STYLES = ("cross", "circle", "dot")
SHAPE_KEYS = ("style", "size", "thickness", "gap", "color", "dot", "no-outline")
SHAPE_DEFAULTS = {"style": "cross", "size": 24, "thickness": 2.0, "gap": 4,
                  "color": "#00ff00", "dot": False, "no-outline": False}
# which shape options make sense for each style
APPLICABLE = {
    "cross": set(SHAPE_KEYS),
    "circle": {"style", "size", "thickness", "color", "dot", "no-outline"},
    "dot": {"style", "size", "color", "no-outline"},
}
BOOL_KEYS = {"dot", "no-outline", "any-window", "hold-right-click", "not-hold-right-click"}
CONTROL_DESTS = {"tray", "profile", "next_profile", "toggle", "enable", "disable", "reset", "quit"}

COLOR_PRESETS = [("Green", "#00ff00"), ("Red", "#ff0044"), ("Cyan", "#00e5ff"),
                 ("Yellow", "#ffee00"), ("Magenta", "#ff00ff"), ("White", "#ffffff")]
VIS_MODES = [("always", "Always"), ("hold", "While holding right click"),
             ("not-hold", "Except while holding right click")]


def log(msg):
    print(f"crosshair: {msg}", file=sys.stderr, flush=True)


# ============================================================================ settings
def _type_error(key, what):
    return ValueError(f"--{key} must be {what}")


def check_value(key, v, cwd=None):
    """Validate and normalise one setting (from the command line, a profile or state)."""
    def whole():
        if isinstance(v, bool) or not isinstance(v, int):
            raise _type_error(key, "a whole number")
        return v

    def number():
        if isinstance(v, bool) or not isinstance(v, (int, float)):
            raise _type_error(key, "a number")
        return float(v)

    def text():
        if not isinstance(v, str):
            raise _type_error(key, "a string")
        return v

    if key == "style":
        if text() not in STYLES:
            raise ValueError(f"--style must be one of: {', '.join(STYLES)}")
        return v
    if key in ("size", "image-size"):
        if whole() <= 0:
            raise ValueError(f"--{key} must be > 0")
        return v
    if key == "thickness":
        if number() <= 0:
            raise ValueError("--thickness must be > 0")
        return float(v)
    if key == "gap":
        if whole() < 0:
            raise ValueError("--gap must be >= 0")
        return v
    if key == "color":
        if not Gdk.RGBA().parse(text()):
            raise ValueError(f"invalid colour: {v}")
        return v
    if key in BOOL_KEYS:
        if not isinstance(v, bool):
            raise _type_error(key, "true or false")
        return v
    if key == "image":
        path = os.path.expanduser(text())
        if not os.path.isabs(path) and cwd:
            path = os.path.join(cwd, path)
        if not os.path.isfile(path):
            raise ValueError(f"--image: no such file: {path}")
        try:
            Gdk.Texture.new_from_filename(path)
        except GLib.Error as e:
            raise ValueError(f"--image: could not load {path}: {e.message}") from None
        return path
    if key in ("focus-app", "focus-title"):
        try:
            re.compile(text())
        except re.error as e:
            raise ValueError(f"--{key}: invalid regex: {e}") from None
        return v
    if key == "opacity":
        if not 0.0 <= number() <= 1.0:
            raise ValueError("--opacity must be between 0.0 and 1.0")
        return float(v)
    if key in ("offset-x", "offset-y"):
        return whole()
    raise ValueError(f"unknown option: {key}")


def check_layer(layer, cwd=None, assume_cross=False):
    """Validate a set of settings given together (one command line or one profile)."""
    out = {k: check_value(k, v, cwd) for k, v in layer.items()}
    shape = [k for k in SHAPE_KEYS if k in out]
    if "image" in out and shape:
        raise ValueError("--image cannot be combined with shape options: "
                         + ", ".join(f"--{k}" for k in shape))
    if "image-size" in out and "image" not in out:
        raise ValueError("--image-size requires --image")
    style = out.get("style") or ("cross" if assume_cross and "image" not in out else None)
    if style:
        bad = [k for k in shape if k not in APPLICABLE[style]]
        if bad:
            raise ValueError(f"with --style {style}, these options have no effect: "
                             + ", ".join(f"--{k}" for k in bad))
    if out.get("any-window") and ("focus-app" in out or "focus-title" in out):
        raise ValueError("--any-window cannot be combined with --focus-app/--focus-title")
    if out.get("hold-right-click") and out.get("not-hold-right-click"):
        raise ValueError("--hold-right-click and --not-hold-right-click are mutually exclusive")
    return out


def overlay(lower, upper):
    """Put one layer of settings on top of another; the upper layer wins conflicts."""
    m = dict(lower)
    for k, v in upper.items():
        if k == "image":
            for s in SHAPE_KEYS:
                m.pop(s, None)
        elif k in SHAPE_KEYS:
            m.pop("image", None)
            m.pop("image-size", None)
        if k == "any-window" and v:
            m.pop("focus-app", None)
            m.pop("focus-title", None)
        elif k in ("focus-app", "focus-title"):
            m.pop("any-window", None)
        if k == "hold-right-click" and v:
            m.pop("not-hold-right-click", None)
        elif k == "not-hold-right-click" and v:
            m.pop("hold-right-click", None)
        m[k] = v
    return m


def resolve(m):
    """Turn merged settings into what the overlay uses (defaults filled in)."""
    s = argparse.Namespace()
    s.image = m.get("image")
    s.image_size = m.get("image-size") if s.image else None
    style = None if s.image else m.get("style", "cross")
    s.style = style
    for k, default in SHAPE_DEFAULTS.items():
        keep = style is not None and k in APPLICABLE[style]
        setattr(s, k.replace("-", "_"), m.get(k, default) if keep else default)
    s.style = style
    s.opacity = m.get("opacity", 1.0)
    s.offset_x = m.get("offset-x", 0)
    s.offset_y = m.get("offset-y", 0)
    s.any_window = bool(m.get("any-window"))
    s.focus_app = None if s.any_window else m.get("focus-app")
    s.focus_title = None if s.any_window else m.get("focus-title")
    if not s.any_window and not s.focus_app and not s.focus_title:
        s.focus_app = DEFAULT_FOCUS_APP
    s.app_re = re.compile(s.focus_app) if s.focus_app else None
    s.title_re = re.compile(s.focus_title) if s.focus_title else None
    s.hold_right_click = bool(m.get("hold-right-click"))
    s.not_hold_right_click = bool(m.get("not-hold-right-click")) and not s.hold_right_click
    return s


def content_key(s):
    """What, if changed, needs the overlay window rebuilt."""
    return (s.image, s.image_size, s.style, s.size, s.thickness, s.gap, s.color, s.dot,
            s.no_outline, s.opacity, s.offset_x, s.offset_y)


def focus_label(s):
    """'Sober' for '^org.vinegarhq.Sober$', else the regex itself."""
    if s.focus_app:
        name = s.focus_app.strip("^$").replace("\\.", ".")
        if re.fullmatch(r"[\w.-]+", name):
            return name.rsplit(".", 1)[-1]
        return s.focus_app
    if s.focus_title:
        return f"title /{s.focus_title}/"
    return "the game"


# ============================================================================ CLI
class CliExit(Exception):
    def __init__(self, status, out):
        super().__init__(status)
        self.status = status
        self.out = out  # [(text, is_error)]


class Parser(argparse.ArgumentParser):
    """argparse that collects its output instead of printing and exiting, so the
    running overlay can answer a forwarded command line on the caller's terminal."""

    def __init__(self, *a, **kw):
        super().__init__(*a, **kw)
        self.out = []

    def _print_message(self, message, file=None):
        if message:
            self.out.append((message, file is sys.stderr))

    def exit(self, status=0, message=None):
        if message:
            self.out.append((message, True))
        raise CliExit(status, self.out)


def make_parser():
    p = Parser(
        prog="crosshair",
        description="Click-through crosshair overlay",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="Examples:" + __doc__.split("Examples:")[1],
        argument_default=argparse.SUPPRESS,
    )
    shape = p.add_argument_group("built-in shape (cannot be combined with --image)")
    shape.add_argument("--style", choices=STYLES, help="cross (default), circle or dot")
    shape.add_argument("--size", type=int,
                       help="arm length / circle radius / dot diameter, px (default 24)")
    shape.add_argument("--thickness", type=float,
                       help="line thickness px (cross, circle; default 2)")
    shape.add_argument("--gap", type=int, help="gap around the centre px (cross only; default 4)")
    shape.add_argument("--color", help="any CSS colour, e.g. '#ff0044' (default #00ff00)")
    shape.add_argument("--dot", action="store_true", help="add a centre dot (cross, circle)")
    shape.add_argument("--no-outline", action="store_true", help="disable the black outline")

    img = p.add_argument_group("custom image (cannot be combined with shape options)")
    img.add_argument("--image", metavar="PATH",
                     help="PNG/JPG/WebP/SVG; alpha is respected")
    img.add_argument("--image-size", type=int, metavar="PX",
                     help="display width in px, aspect ratio kept (default: native size)")

    vis = p.add_argument_group("visibility (combined with AND)")
    vis.add_argument("--focus-app", metavar="REGEX",
                     help="only show while the focused window's app-id matches (niri). "
                          f"Default if no focus option is given: '{DEFAULT_FOCUS_APP}'")
    vis.add_argument("--focus-title", metavar="REGEX",
                     help="only show while the focused window's title matches (niri)")
    vis.add_argument("--any-window", action="store_true",
                     help="show regardless of the focused window (disables the default --focus-app)")
    mouse = vis.add_mutually_exclusive_group()
    mouse.add_argument("--hold-right-click", action="store_true",
                       help="only show while the right mouse button is held")
    mouse.add_argument("--not-hold-right-click", action="store_true",
                       help="only show while the right mouse button is NOT held")

    common = p.add_argument_group("common")
    common.add_argument("--opacity", type=float, help="0.0 - 1.0 (default 1.0)")
    common.add_argument("--offset-x", type=int, help="shift from centre, px")
    common.add_argument("--offset-y", type=int, help="shift from centre, px")

    ctl = p.add_argument_group("control (also work against a running overlay)")
    ctl.add_argument("--tray", action="store_true", help="show a tray icon (StatusNotifierItem)")
    ctl.add_argument("--profile", metavar="NAME", help="switch to a profile from profiles.toml")
    ctl.add_argument("--next-profile", action="store_true", help="switch to the next profile")
    onoff = ctl.add_mutually_exclusive_group()
    onoff.add_argument("--toggle", action="store_true", help="switch the overlay on/off")
    onoff.add_argument("--enable", action="store_true", help="switch the overlay on")
    onoff.add_argument("--disable", action="store_true", help="switch the overlay off")
    ctl.add_argument("--reset", action="store_true",
                     help="drop changes made while running (back to the profile)")
    ctl.add_argument("--quit", action="store_true", help="stop the running overlay")
    return p


def parse_cli(argv, cwd, assume_cross):
    p = make_parser()
    ns = vars(p.parse_args(argv))
    ctl = {k: ns.pop(k) for k in list(ns) if k in CONTROL_DESTS}
    layer = {dest.replace("_", "-"): v for dest, v in ns.items()}
    try:
        layer = check_layer(layer, cwd, assume_cross)
    except ValueError as e:
        p.error(str(e))
    return layer, ctl


# ============================================================================ files
def config_path():
    return os.path.join(GLib.get_user_config_dir(), "crosshair", "profiles.toml")


def state_path():
    return os.path.join(GLib.get_user_state_dir(), "crosshair", "state.json")


PROFILES_TEMPLATE = """\
# crosshair profiles: one table per profile, keys are the long command-line options
# without dashes (see `crosshair --help`). Changes are picked up automatically.
#
# [profiles.sniper]
# style = "dot"
# size = 6
# color = "#ff0044"
#
# [profiles.hip-fire]
# style = "circle"
# size = 18
# not-hold-right-click = true
"""


def load_profiles():
    profiles, errors = {"default": {}}, []
    path = config_path()
    try:
        with open(path, "rb") as f:
            data = tomllib.load(f)
    except FileNotFoundError:
        return profiles, errors
    except (OSError, tomllib.TOMLDecodeError) as e:
        return profiles, [f"{path}: {e}"]
    tables = data.get("profiles", {})
    if not isinstance(tables, dict):
        return profiles, [f"{path}: [profiles] must be a table"]
    for name, layer in tables.items():
        if not isinstance(layer, dict):
            errors.append(f"profile '{name}': must be a table")
            continue
        try:
            profiles[name] = check_layer(layer, os.path.dirname(path))
        except ValueError as e:
            errors.append(f"profile '{name}': {e}")
    return profiles, errors


def load_state():
    try:
        with open(state_path()) as f:
            st = json.load(f)
    except (OSError, ValueError):
        return {}
    return st if isinstance(st, dict) else {}


def save_state(st):
    path = state_path()
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "w") as f:
            json.dump(st, f, indent=2)
        os.replace(tmp, path)
    except OSError as e:
        log(f"could not save state: {e}")


# ============================================================================ drawing
def parse_rgb(color):
    rgba = Gdk.RGBA()
    rgba.parse(color)
    return (rgba.red, rgba.green, rgba.blue)


def paint_shape(cr, style, cx, cy, size, gap, thickness, rgb, outline, dot, alpha):
    """Draw a built-in crosshair centred at (cx, cy)."""
    black = (0, 0, 0)

    def stroke(path_fn, lw, color):
        cr.new_path()
        path_fn()
        cr.set_source_rgb(*color)
        cr.set_line_width(lw)
        cr.set_line_cap(cairo.LINE_CAP_BUTT)
        cr.stroke()

    def fill(path_fn, color):
        cr.new_path()
        path_fn()
        cr.set_source_rgb(*color)
        cr.fill()

    def cross_path():
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            cr.move_to(cx + dx * gap, cy + dy * gap)
            cr.line_to(cx + dx * (gap + size), cy + dy * (gap + size))

    def circle_path():
        cr.arc(cx, cy, size, 0, 2 * math.pi)

    def dot_path(r):
        return lambda: cr.arc(cx, cy, r, 0, 2 * math.pi)

    cr.push_group()  # so opacity applies to the whole crosshair uniformly
    if style == "cross":
        if outline:
            stroke(cross_path, thickness + 2, black)
        stroke(cross_path, thickness, rgb)
    elif style == "circle":
        if outline:
            stroke(circle_path, thickness + 2, black)
        stroke(circle_path, thickness, rgb)
    if style == "dot" or dot:
        r = max(size / 4, 1.5) if style == "dot" else max(thickness, 1.5)
        if outline:
            fill(dot_path(r + 1), black)
        fill(dot_path(r), rgb)
    cr.pop_group_to_source()
    cr.paint_with_alpha(alpha)


def shape_extent(s):
    """Distance from the centre to the outer edge of a built-in crosshair, px."""
    base = {"cross": s.gap + s.size, "circle": s.size + s.thickness / 2,
            "dot": max(s.size / 4, 1.5)}[s.style]
    return base + (2 if not s.no_outline else 1)


def load_texture_surface(path):
    """An image as a cairo surface (premultiplied ARGB32, like cairo wants)."""
    tex = Gdk.Texture.new_from_filename(path)
    dl = Gdk.TextureDownloader.new(tex)
    dl.set_format(Gdk.MemoryFormat.B8G8R8A8_PREMULTIPLIED)
    data, stride = dl.download_bytes()
    buf = bytearray(data.get_data())
    return cairo.ImageSurface.create_for_data(buf, cairo.FORMAT_ARGB32,
                                              tex.get_width(), tex.get_height(), stride)


def render_icon(s, px, enabled):
    """The current crosshair as an icon: (width, height, ARGB32 big-endian bytes)."""
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, px, px)
    cr = cairo.Context(surf)
    alpha = 1.0 if enabled else 0.35
    if s.image:
        try:
            img = load_texture_surface(s.image)
            k = min(px / img.get_width(), px / img.get_height())
            cr.translate((px - img.get_width() * k) / 2, (px - img.get_height() * k) / 2)
            cr.scale(k, k)
            cr.set_source_surface(img, 0, 0)
            cr.paint_with_alpha(alpha)
        except (GLib.Error, cairo.Error):
            pass
    else:
        k = (px / 2 - 1) / shape_extent(s)
        # scale the geometry, but keep strokes readable at icon size
        thickness = max(s.thickness * k, px / 12)
        paint_shape(cr, s.style, px / 2, px / 2, s.size * k, s.gap * k, thickness,
                    parse_rgb(s.color), not s.no_outline, s.dot, alpha)
    surf.flush()
    # cairo: native-endian premultiplied ARGB; SNI: big-endian straight ARGB
    w, h, stride = surf.get_width(), surf.get_height(), surf.get_stride()
    src = surf.get_data()
    little = sys.byteorder == "little"
    out = bytearray(w * h * 4)
    o = 0
    for y in range(h):
        row = y * stride
        for x in range(w):
            i = row + 4 * x
            if little:
                b, g, r, a = src[i], src[i + 1], src[i + 2], src[i + 3]
            else:
                a, r, g, b = src[i], src[i + 1], src[i + 2], src[i + 3]
            if 0 < a < 255:
                r, g, b = (min(255, c * 255 // a) for c in (r, g, b))
            out[o:o + 4] = bytes((a, r, g, b))
            o += 4
    return (w, h, bytes(out))


def swatch_png(color, px=16):
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, px, px)
    cr = cairo.Context(surf)
    cr.arc(px / 2, px / 2, px / 2 - 1, 0, 2 * math.pi)
    cr.set_source_rgb(*parse_rgb(color))
    cr.fill_preserve()
    cr.set_source_rgba(0, 0, 0, 0.6)
    cr.set_line_width(1)
    cr.stroke()
    buf = io.BytesIO()
    surf.write_to_png(buf)
    return buf.getvalue()


# ============================================================================ tray
SNI_XML = """
<node>
  <interface name="org.kde.StatusNotifierItem">
    <property name="Category" type="s" access="read"/>
    <property name="Id" type="s" access="read"/>
    <property name="Title" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="WindowId" type="i" access="read"/>
    <property name="IconName" type="s" access="read"/>
    <property name="IconPixmap" type="a(iiay)" access="read"/>
    <property name="OverlayIconName" type="s" access="read"/>
    <property name="OverlayIconPixmap" type="a(iiay)" access="read"/>
    <property name="AttentionIconName" type="s" access="read"/>
    <property name="AttentionIconPixmap" type="a(iiay)" access="read"/>
    <property name="AttentionMovieName" type="s" access="read"/>
    <property name="ToolTip" type="(sa(iiay)ss)" access="read"/>
    <property name="ItemIsMenu" type="b" access="read"/>
    <property name="Menu" type="o" access="read"/>
    <property name="IconThemePath" type="s" access="read"/>
    <method name="ContextMenu"><arg name="x" type="i" direction="in"/><arg name="y" type="i" direction="in"/></method>
    <method name="Activate"><arg name="x" type="i" direction="in"/><arg name="y" type="i" direction="in"/></method>
    <method name="SecondaryActivate"><arg name="x" type="i" direction="in"/><arg name="y" type="i" direction="in"/></method>
    <method name="Scroll"><arg name="delta" type="i" direction="in"/><arg name="orientation" type="s" direction="in"/></method>
    <signal name="NewTitle"/>
    <signal name="NewIcon"/>
    <signal name="NewAttentionIcon"/>
    <signal name="NewOverlayIcon"/>
    <signal name="NewToolTip"/>
    <signal name="NewStatus"><arg name="status" type="s"/></signal>
  </interface>
</node>"""

MENU_XML = """
<node>
  <interface name="com.canonical.dbusmenu">
    <property name="Version" type="u" access="read"/>
    <property name="TextDirection" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="IconThemePath" type="as" access="read"/>
    <method name="GetLayout">
      <arg name="parentId" type="i" direction="in"/>
      <arg name="recursionDepth" type="i" direction="in"/>
      <arg name="propertyNames" type="as" direction="in"/>
      <arg name="revision" type="u" direction="out"/>
      <arg name="layout" type="(ia{sv}av)" direction="out"/>
    </method>
    <method name="GetGroupProperties">
      <arg name="ids" type="ai" direction="in"/>
      <arg name="propertyNames" type="as" direction="in"/>
      <arg name="properties" type="a(ia{sv})" direction="out"/>
    </method>
    <method name="GetProperty">
      <arg name="id" type="i" direction="in"/>
      <arg name="name" type="s" direction="in"/>
      <arg name="value" type="v" direction="out"/>
    </method>
    <method name="Event">
      <arg name="id" type="i" direction="in"/>
      <arg name="eventId" type="s" direction="in"/>
      <arg name="data" type="v" direction="in"/>
      <arg name="timestamp" type="u" direction="in"/>
    </method>
    <method name="EventGroup">
      <arg name="events" type="a(isvu)" direction="in"/>
      <arg name="idErrors" type="ai" direction="out"/>
    </method>
    <method name="AboutToShow">
      <arg name="id" type="i" direction="in"/>
      <arg name="needUpdate" type="b" direction="out"/>
    </method>
    <method name="AboutToShowGroup">
      <arg name="ids" type="ai" direction="in"/>
      <arg name="updatesNeeded" type="ai" direction="out"/>
      <arg name="idErrors" type="ai" direction="out"/>
    </method>
    <signal name="ItemsPropertiesUpdated">
      <arg name="updatedProps" type="a(ia{sv})"/>
      <arg name="removedProps" type="a(ias)"/>
    </signal>
    <signal name="LayoutUpdated">
      <arg name="revision" type="u"/>
      <arg name="parent" type="i"/>
    </signal>
    <signal name="ItemActivationRequested">
      <arg name="id" type="i"/>
      <arg name="timestamp" type="u"/>
    </signal>
  </interface>
</node>"""

SNI_PATH = "/StatusNotifierItem"
MENU_PATH = "/MenuBar"
WATCHER = "org.kde.StatusNotifierWatcher"

# dbusmenu property name -> GVariant type
MENU_PROP_TYPES = {"label": "s", "enabled": "b", "visible": "b", "type": "s",
                   "toggle-type": "s", "toggle-state": "i", "children-display": "s",
                   "icon-data": "ay"}


class MenuItem:
    def __init__(self, key, label=None, action=None, children=None, **props):
        self.key = key
        self.action = action
        self.children = children or []
        self.props = dict(props)
        if label is not None:
            self.props["label"] = label
        if self.children:
            self.props["children-display"] = "submenu"


def separator(key):
    return MenuItem(key, type="separator")


def radio(key, label, checked, action, **props):
    return MenuItem(key, label, action, **{"toggle-type": "radio",
                                           "toggle-state": 1 if checked else 0}, **props)


def check(key, label, checked, action, **props):
    return MenuItem(key, label, action, **{"toggle-type": "checkmark",
                                           "toggle-state": 1 if checked else 0}, **props)


class Tray:
    """StatusNotifierItem + com.canonical.dbusmenu on the app's own bus connection."""

    def __init__(self, app):
        self.app = app
        self.conn = app.get_dbus_connection()
        self.revision = 1
        self.ids = {"root": 0}
        self.nodes = {}
        self.pixmaps = []
        sni = Gio.DBusNodeInfo.new_for_xml(SNI_XML).interfaces[0]
        menu = Gio.DBusNodeInfo.new_for_xml(MENU_XML).interfaces[0]
        self.regs = [
            self.conn.register_object(SNI_PATH, sni, self._sni_call, self._sni_get, None),
            self.conn.register_object(MENU_PATH, menu, self._menu_call, self._menu_get, None),
        ]
        self._render()
        # the watcher lives in the bar (DMS/quickshell): register whenever it (re)appears
        self.watch = Gio.bus_watch_name_on_connection(
            self.conn, WATCHER, Gio.BusNameWatcherFlags.NONE, self._watcher_appeared, None)

    def _watcher_appeared(self, conn, _name, _owner):
        conn.call(WATCHER, "/StatusNotifierWatcher", WATCHER, "RegisterStatusNotifierItem",
                  GLib.Variant("(s)", (conn.get_unique_name(),)), None,
                  Gio.DBusCallFlags.NONE, -1, None, self._registered)

    def _registered(self, conn, res):
        try:
            conn.call_finish(res)
        except GLib.Error as e:
            log(f"tray: could not register with {WATCHER}: {e.message}")

    # ---- state changes
    def changed(self, icon=True):
        """Settings or on/off changed (icon=True), or just what is showing."""
        if icon:
            self._render()
        for sig in (("NewIcon", "NewToolTip") if icon else ("NewToolTip",)):
            self.conn.emit_signal(None, SNI_PATH, "org.kde.StatusNotifierItem", sig, None)
        self.revision += 1
        self.conn.emit_signal(None, MENU_PATH, "com.canonical.dbusmenu", "LayoutUpdated",
                              GLib.Variant("(ui)", (self.revision, 0)))

    def _render(self):
        s, on = self.app.s, self.app.enabled
        self.pixmaps = [render_icon(s, px, on) for px in (22, 32, 48)]

    # ---- StatusNotifierItem
    def _sni_get(self, _conn, _sender, _path, _iface, name):
        app = self.app
        props = {
            "Category": ("s", "ApplicationStatus"),
            "Id": ("s", "crosshair"),
            "Title": ("s", "Crosshair"),
            # stays Active when off: some hosts hide Passive items, and the icon must
            # stay clickable to switch the overlay back on
            "Status": ("s", "Active"),
            "WindowId": ("i", 0),
            "IconName": ("s", ""),
            "IconPixmap": ("a(iiay)", self.pixmaps),
            "OverlayIconName": ("s", ""),
            "OverlayIconPixmap": ("a(iiay)", []),
            "AttentionIconName": ("s", ""),
            "AttentionIconPixmap": ("a(iiay)", []),
            "AttentionMovieName": ("s", ""),
            "ToolTip": ("(sa(iiay)ss)", ("", [], "Crosshair", app.summary())),
            "ItemIsMenu": ("b", False),
            "Menu": ("o", MENU_PATH),
            "IconThemePath": ("s", ""),
        }
        t, v = props[name]
        return GLib.Variant(t, v)

    def _sni_call(self, _conn, _sender, _path, _iface, method, params, inv):
        if method == "Activate":
            GLib.idle_add(self._once(self.app.toggle_enabled))
        elif method == "SecondaryActivate":
            GLib.idle_add(self._once(lambda: self.app.step_profile(1)))
        elif method == "Scroll":
            delta, _orientation = params.unpack()
            if delta:
                GLib.idle_add(self._once(lambda: self.app.step_profile(1 if delta > 0 else -1)))
        inv.return_value(None)

    @staticmethod
    def _once(fn):
        def run():
            fn()
            return False
        return run

    # ---- menu
    def _id(self, key):
        if key not in self.ids:
            self.ids[key] = len(self.ids)
        return self.ids[key]

    def _build(self):
        app, s = self.app, self.app.s
        shape = s.image is None
        profiles = [radio(f"profile:{n}", n.capitalize() if n == "default" else n,
                          n == app.profile, (lambda n=n: app.set_profile(n)))
                    for n in app.profiles]
        profiles += [separator("sep:profiles"),
                     MenuItem("open-profiles", "Open profiles file", app.open_profiles)]
        mode = "hold" if s.hold_right_click else "not-hold" if s.not_hold_right_click else "always"
        visibility = [radio(f"vis:{m}", label, m == mode, (lambda m=m: app.set_visibility(m)))
                      for m, label in VIS_MODES]
        visibility += [separator("sep:vis"),
                       check("focus", f"Only while {focus_label(resolve_focus_hint(app))} is focused",
                             not s.any_window, app.toggle_focus_filter)]
        styles = [radio(f"style:{st}", st.capitalize(), st == s.style,
                        (lambda st=st: app.set_shape("style", st))) for st in STYLES]
        colors = [radio(f"color:{c}", name, shape and s.color.lower() == c, (lambda c=c: app.set_shape("color", c)),
                        **{"icon-data": swatch_png(c)}) for name, c in COLOR_PRESETS]
        items = [
            MenuItem("status", f"Crosshair: {app.status_text()}", enabled=False),
            separator("sep:top"),
            check("enabled", "Enabled", app.enabled, app.toggle_enabled),
            MenuItem("profile", "Profile", children=profiles),
            MenuItem("visibility", "Visibility", children=visibility),
            MenuItem("style", "Style", children=styles),
            MenuItem("color", "Colour", children=colors, enabled=shape),
        ]
        if app.tweaks:
            items.append(MenuItem("reset", "Reset changes", app.reset_tweaks))
        items += [separator("sep:bottom"), MenuItem("quit", "Quit", app.quit_app)]
        root = MenuItem("root", children=items)
        self.nodes = {}
        self._index(root)
        return root

    def _index(self, node):
        node.id = self._id(node.key)
        self.nodes[node.id] = node
        for c in node.children:
            self._index(c)

    @staticmethod
    def _props(node, names=None):
        return {k: GLib.Variant(MENU_PROP_TYPES[k], v) for k, v in node.props.items()
                if not names or k in names}

    def _layout(self, node, depth, names):
        children = []
        if depth != 0:
            children = [GLib.Variant("(ia{sv}av)", self._layout(c, depth - 1, names))
                        for c in node.children]
        return (node.id, self._props(node, names), children)

    def _menu_get(self, _conn, _sender, _path, _iface, name):
        return {"Version": GLib.Variant("u", 3), "TextDirection": GLib.Variant("s", "ltr"),
                "Status": GLib.Variant("s", "normal"),
                "IconThemePath": GLib.Variant("as", [])}[name]

    def _menu_call(self, _conn, _sender, _path, _iface, method, params, inv):
        if method == "GetLayout":
            parent, depth, names = params.unpack()
            root = self._build()
            node = self.nodes.get(parent, root)
            inv.return_value(GLib.Variant("(u(ia{sv}av))",
                                          (self.revision, self._layout(node, depth, names))))
        elif method == "GetGroupProperties":
            ids, names = params.unpack()
            if not self.nodes:
                self._build()
            out = [(i, self._props(self.nodes[i], names)) for i in ids if i in self.nodes]
            inv.return_value(GLib.Variant("(a(ia{sv}))", (out,)))
        elif method == "GetProperty":
            i, name = params.unpack()
            node = self.nodes.get(i)
            if node is None or name not in node.props:
                inv.return_dbus_error("com.canonical.dbusmenu.Error", f"no property {name} on {i}")
                return
            inv.return_value(GLib.Variant("(v)", (self._props(node)[name],)))
        elif method == "Event":
            i, event, _data, _ts = params.unpack()
            self._event(i, event)
            inv.return_value(None)
        elif method == "EventGroup":
            (events,) = params.unpack()
            errors = [i for i, event, _d, _t in events if not self._event(i, event)]
            inv.return_value(GLib.Variant("(ai)", (errors,)))
        elif method == "AboutToShow":
            inv.return_value(GLib.Variant("(b)", (False,)))
        elif method == "AboutToShowGroup":
            inv.return_value(GLib.Variant("(aiai)", ([], [])))
        else:
            inv.return_dbus_error("org.freedesktop.DBus.Error.UnknownMethod", method)

    def _event(self, i, event):
        node = self.nodes.get(i)
        if node is None:
            return False
        if event == "clicked" and node.action:
            GLib.idle_add(self._once(node.action))  # reply to the host first
        return True


def resolve_focus_hint(app):
    """Settings as if the focus filter were on: to name the window in the menu."""
    m = overlay(overlay(app.base, app.profiles.get(app.profile, {})), app.tweaks)
    m.pop("any-window", None)
    return resolve(m)


# ============================================================================ app
class Crosshair(Gtk.Application):
    def __init__(self):
        super().__init__(application_id=APP_ID,
                         flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
        self.started = False
        self.base = {}          # settings from the command line the overlay started with
        self.tweaks = {}        # changes made while running
        self.profiles = {"default": {}}
        self.profile = "default"
        self.enabled = True
        self.s = None
        self.win = None
        self.base_area = self.pic = None
        self.tray = None
        # visibility state
        self.windows = {}
        self.focused_id = None
        self.pressed = set()    # device paths currently holding BTN_RIGHT
        self.visible_now = False
        # watchers
        self.niri_proc = None
        self.niri_retry = None
        self.mouse_on = False
        self.devices = {}       # path -> (InputDevice, watch id)

    # ---- command lines (ours, and forwarded ones while we are running)
    def do_command_line(self, cl):
        try:
            layer, ctl = parse_cli(cl.get_arguments()[1:], cl.get_cwd(),
                                   assume_cross=not self.started)
        except CliExit as e:
            for text, err in e.out:
                (cl.printerr_literal if err else cl.print_literal)(text)
            return e.status
        if self.started:
            return self._remote(cl, layer, ctl)
        return self._start(cl, layer, ctl)

    def do_activate(self):  # D-Bus activation without a command line
        if not self.started:
            self._start(None, {}, {})

    def _start(self, cl, layer, ctl):
        def fail(msg):
            if cl:
                cl.printerr_literal(f"crosshair: {msg}\n")
            else:
                log(msg)
            return 1

        if ctl.get("quit"):
            return 0
        if not LayerShell.is_supported():
            return fail("wlr-layer-shell is not supported by this compositor.")
        self.base = layer
        self._load_profiles()
        st = load_state()
        self.enabled = st.get("enabled", True) is not False
        if st.get("profile") in self.profiles:
            self.profile = st["profile"]
        tweaks = st.get("tweaks")
        if isinstance(tweaks, dict):
            try:
                self.tweaks = check_layer(tweaks)
            except ValueError as e:
                log(f"ignoring saved changes: {e}")
        err = self._control(ctl)
        if err:
            return fail(err)
        self.s = self._resolve()
        # the same hard requirements as ever: refuse to start rather than show nothing
        for problem in self._ensure_watchers(fatal=True):
            return fail(problem)
        self.hold()
        self.started = True
        self._build_window()
        self.update_visibility()
        self._watch_profiles()
        if ctl.get("tray"):
            self._start_tray()
        self._save_state()
        return 0

    def _remote(self, cl, layer, ctl):
        if ctl.get("quit"):
            self.quit_app()
            return 0
        err = self._control(ctl)
        if err:
            cl.printerr_literal(f"crosshair: {err}\n")
            return 1
        if layer:
            self.tweaks = overlay(self.tweaks, layer)
        for warning in self.apply():
            cl.printerr_literal(f"crosshair: warning: {warning}\n")
        if ctl.get("tray") and self.tray is None:
            self._start_tray()
        cl.print_literal(f"crosshair: {self.summary()}\n")
        return 0

    def _control(self, ctl):
        if "profile" in ctl:
            if ctl["profile"] not in self.profiles:
                return (f"no such profile: {ctl['profile']} (have: {', '.join(self.profiles)})")
            self.profile = ctl["profile"]
            self.tweaks = {}
        if ctl.get("next_profile"):
            self._step_profile_state(1)
        if ctl.get("reset"):
            self.tweaks = {}
        if ctl.get("toggle"):
            self.enabled = not self.enabled
        elif ctl.get("enable"):
            self.enabled = True
        elif ctl.get("disable"):
            self.enabled = False
        return None

    # ---- settings
    def _resolve(self):
        return resolve(overlay(overlay(self.base, self.profiles.get(self.profile, {})),
                               self.tweaks))

    def apply(self):
        """Re-resolve settings and bring the overlay, watchers and tray in line."""
        new = self._resolve()
        rebuild = content_key(new) != content_key(self.s)
        self.s = new
        if rebuild:
            self._build_window()
        warnings = self._ensure_watchers(fatal=False)
        self.update_visibility()
        self._save_state()
        if self.tray:
            self.tray.changed()
        for w in warnings:
            log(f"warning: {w}")
        return warnings

    def _save_state(self):
        save_state({"enabled": self.enabled, "profile": self.profile, "tweaks": self.tweaks})

    def _load_profiles(self):
        self.profiles, errors = load_profiles()
        for e in errors:
            log(e)
        if self.profile not in self.profiles:
            self.profile = "default"

    def _watch_profiles(self):
        f = Gio.File.new_for_path(config_path())
        self.profiles_mon = f.monitor_file(Gio.FileMonitorFlags.WATCH_MOVES, None)
        self.profiles_mon.connect("changed", self._on_profiles_changed)

    def _on_profiles_changed(self, _mon, _f, _other, event):
        if event in (Gio.FileMonitorEvent.CHANGES_DONE_HINT, Gio.FileMonitorEvent.CREATED,
                     Gio.FileMonitorEvent.DELETED, Gio.FileMonitorEvent.RENAMED,
                     Gio.FileMonitorEvent.MOVED_IN, Gio.FileMonitorEvent.MOVED_OUT):
            self._load_profiles()
            self.apply()

    # ---- actions (tray menu, clicks)
    def toggle_enabled(self):
        self.enabled = not self.enabled
        self.apply()

    def set_profile(self, name):
        self.profile = name
        self.tweaks = {}
        self.apply()

    def _step_profile_state(self, step):
        names = list(self.profiles)
        i = names.index(self.profile) if self.profile in names else 0
        self.profile = names[(i + step) % len(names)]
        self.tweaks = {}

    def step_profile(self, step):
        self._step_profile_state(step)
        self.apply()

    def set_visibility(self, mode):
        self.tweaks = overlay(self.tweaks, {"hold-right-click": mode == "hold",
                                            "not-hold-right-click": mode == "not-hold"})
        self.apply()

    def toggle_focus_filter(self):
        self.tweaks = overlay(self.tweaks, {"any-window": not self.s.any_window})
        self.apply()

    def set_shape(self, key, value):
        self.tweaks = overlay(self.tweaks, {key: value})
        self.apply()

    def reset_tweaks(self):
        self.tweaks = {}
        self.apply()

    def open_profiles(self):
        path = config_path()
        if not os.path.exists(path):
            try:
                os.makedirs(os.path.dirname(path), exist_ok=True)
                with open(path, "w") as f:
                    f.write(PROFILES_TEMPLATE)
            except OSError as e:
                log(f"could not create {path}: {e}")
                return
        try:
            Gio.AppInfo.launch_default_for_uri(Gio.File.new_for_path(path).get_uri(), None)
        except GLib.Error as e:
            log(f"could not open {path}: {e.message}")

    def quit_app(self):
        self.release()
        self.quit()

    # ---- status text
    def status_text(self):
        if not self.enabled:
            return "off"
        if self.visible_now:
            return "showing"
        if not self.focus_ok():
            return f"waiting for {focus_label(self.s)}"
        if self.s.hold_right_click:
            return "hold right click to show"
        return "hidden while right click is held"

    def summary(self):
        mode = ("while holding right click" if self.s.hold_right_click else
                "except while holding right click" if self.s.not_hold_right_click else "always")
        where = "any window" if self.s.any_window else focus_label(self.s)
        changed = " (changed)" if self.tweaks else ""
        return f"{self.status_text()}. Profile {self.profile}{changed}; {mode}; {where}"

    # ---- overlay window
    def _build_window(self):
        if self.win is not None:
            self.win.destroy()
        s = self.s
        win = Gtk.ApplicationWindow(application=self)
        self.win = win
        win.set_decorated(False)
        win.set_child(self._build_content())
        win.set_default_size(self.cw, self.ch)

        # layer-shell (before the window is realized)
        LayerShell.init_for_window(win)
        LayerShell.set_namespace(win, "crosshair")
        LayerShell.set_layer(win, LayerShell.Layer.OVERLAY)
        LayerShell.set_keyboard_mode(win, LayerShell.KeyboardMode.NONE)
        LayerShell.set_exclusive_zone(win, -1)
        if s.offset_x or s.offset_y:
            LayerShell.set_anchor(win, LayerShell.Edge.LEFT, True)
            LayerShell.set_anchor(win, LayerShell.Edge.TOP, True)
            win.connect("map", self._place_with_offset)

        # transparent background (beats theme rules)
        win.add_css_class("crosshair-overlay")
        if not getattr(self, "_css_done", False):
            css = Gtk.CssProvider()
            css.load_from_string("""
                window.crosshair-overlay,
                window.crosshair-overlay.background,
                window.crosshair-overlay:backdrop,
                window.crosshair-overlay.csd,
                window.crosshair-overlay > * {
                    background: none;
                    background-color: rgba(0, 0, 0, 0);
                    box-shadow: none; border: none; outline: none;
                }""")
            Gtk.StyleContext.add_provider_for_display(
                Gdk.Display.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_USER)
            self._css_done = True

        win.connect("realize", self._make_click_through)
        win.connect("map", self._make_click_through)
        win.present()

    def _make_click_through(self, win):
        surface = win.get_surface()
        if surface is not None:
            surface.set_input_region(cairo.Region())

    def _place_with_offset(self, win):
        s = self.s
        monitor = Gdk.Display.get_default().get_monitor_at_surface(win.get_surface())
        if monitor is None:
            return
        geo = monitor.get_geometry()
        LayerShell.set_margin(win, LayerShell.Edge.LEFT, geo.width // 2 - self.cw // 2 + s.offset_x)
        LayerShell.set_margin(win, LayerShell.Edge.TOP, geo.height // 2 - self.ch // 2 + s.offset_y)

    def _build_content(self):
        s = self.s
        self.pic = None
        if s.image:
            try:
                tex = Gdk.Texture.new_from_filename(s.image)
                w, h = tex.get_width(), tex.get_height()
            except GLib.Error as e:
                log(f"could not load image '{s.image}': {e.message}")
                tex, w, h = None, 1, 1
            if tex is not None:
                if s.image_size:
                    h = max(1, round(h * s.image_size / w))
                    w = s.image_size
                self.pic = Gtk.Picture.new_for_paintable(tex)
                self.pic.set_can_shrink(True)
                self.pic.set_content_fit(Gtk.ContentFit.FILL)
                self.pic.set_size_request(w, h)
                self.pic.set_opacity(0.0)
        else:
            self.rgb = parse_rgb(s.color)
            w = h = 2 * (s.size + s.gap + int(s.thickness) + 4)
        self.cw, self.ch = w, h

        # `base_area` always paints something, so GTK always has a frame to commit.
        self.base_area = Gtk.DrawingArea()
        self.base_area.set_content_width(w)
        self.base_area.set_content_height(h)
        self.base_area.set_draw_func(self.draw)
        ov = Gtk.Overlay()
        ov.set_child(self.base_area)
        if self.pic is not None:
            ov.add_overlay(self.pic)
        return ov

    def draw(self, _area, cr, width, height):
        s = self.s
        # near-invisible pixel (alpha 1/255, black) -> never an empty frame
        cr.rectangle(0, 0, 1, 1)
        cr.set_source_rgba(0, 0, 0, 1 / 255)
        cr.fill()
        if s.image or not self.visible_now:
            return
        paint_shape(cr, s.style, width / 2, height / 2, s.size, s.gap, s.thickness,
                    self.rgb, not s.no_outline, s.dot, s.opacity)

    # ---- visibility
    def focus_ok(self):
        s = self.s
        if not (s.app_re or s.title_re):
            return True
        w = self.windows.get(self.focused_id)
        if not w:
            return False
        if s.app_re and not s.app_re.search(w.get("app_id") or ""):
            return False
        if s.title_re and not s.title_re.search(w.get("title") or ""):
            return False
        return True

    def mouse_ok(self):
        if self.s.hold_right_click:
            return bool(self.pressed)
        if self.s.not_hold_right_click:
            return not self.pressed
        return True

    def update_visibility(self):
        was = self.visible_now
        self.visible_now = self.enabled and self.focus_ok() and self.mouse_ok()
        # NOTE: we never set the window opacity to 0 or unmap it. GTK skips
        # rendering when the frame would be empty, which leaves the old frame on
        # screen. Instead we redraw; draw() always paints a near-invisible pixel.
        if self.pic is not None:
            self.pic.set_opacity(self.s.opacity if self.visible_now else 0.0)
        if self.base_area is not None:
            self.base_area.queue_draw()
        if self.tray and was != self.visible_now:
            self.tray.changed(icon=False)

    # ---- watchers
    def _ensure_watchers(self, fatal):
        problems = []
        if self.s.app_re or self.s.title_re:
            p = self._start_niri()
            if p:
                problems.append(p)
        if self.s.hold_right_click or self.s.not_hold_right_click:
            p = self._start_mouse(fatal)
            if p:
                problems.append(p)
        return problems

    # niri focus tracking; reconnects if the event stream ends
    def _start_niri(self):
        if self.niri_proc is not None or self.niri_retry is not None:
            return None
        if not os.environ.get("NIRI_SOCKET"):
            return ("window filtering needs niri (NIRI_SOCKET is not set); "
                    "use --any-window to disable it")
        try:
            proc = Gio.Subprocess.new(["niri", "msg", "--json", "event-stream"],
                                      Gio.SubprocessFlags.STDOUT_PIPE)
        except GLib.Error as e:
            return f"could not run `niri msg event-stream`: {e.message}"
        self.niri_proc = proc
        stream = Gio.DataInputStream.new(proc.get_stdout_pipe())
        stream.read_line_async(GLib.PRIORITY_DEFAULT, None, self._on_niri_line)
        return None

    def _on_niri_line(self, stream, res):
        try:
            line, _ = stream.read_line_finish_utf8(res)
        except GLib.Error:
            line = None
        if line is None:
            self._niri_lost()
            return
        try:
            self._on_niri_event(json.loads(line))
        except (ValueError, KeyError, TypeError):
            pass
        stream.read_line_async(GLib.PRIORITY_DEFAULT, None, self._on_niri_line)

    def _niri_lost(self):
        self.niri_proc = None
        self.windows, self.focused_id = {}, None
        self.update_visibility()
        self.niri_retry = GLib.timeout_add_seconds(2, self._niri_reconnect)

    def _niri_reconnect(self):
        self.niri_retry = None
        problem = self._start_niri()
        if problem:
            log(f"{problem}; retrying")
            self.niri_retry = GLib.timeout_add_seconds(5, self._niri_reconnect)
        return False

    def _on_niri_event(self, ev):
        if "WindowsChanged" in ev:
            wins = ev["WindowsChanged"]["windows"]
            self.windows = {w["id"]: w for w in wins}
            self.focused_id = next((w["id"] for w in wins if w.get("is_focused")), None)
        elif "WindowOpenedOrChanged" in ev:
            w = ev["WindowOpenedOrChanged"]["window"]
            self.windows[w["id"]] = w
            if w.get("is_focused"):
                self.focused_id = w["id"]
        elif "WindowClosed" in ev:
            wid = ev["WindowClosed"]["id"]
            self.windows.pop(wid, None)
            if self.focused_id == wid:
                self.focused_id = None
        elif "WindowFocusChanged" in ev:
            self.focused_id = ev["WindowFocusChanged"]["id"]
        else:
            return
        self.update_visibility()

    # global right-click tracking (evdev, read-only: nothing is grabbed); picks up
    # mice that appear later, e.g. a wireless receiver reconnecting
    def _start_mouse(self, fatal):
        if self.mouse_on:
            return None
        try:
            import evdev
            from evdev import ecodes
        except ImportError:
            return "--hold-right-click/--not-hold-right-click need the python 'evdev' package."
        self._evdev, self._ecodes = evdev, ecodes
        denied = sum(self._add_mouse(path) == "denied" for path in evdev.list_devices())
        if not self.devices and denied:
            return ("no permission to read /dev/input/*. Add yourself to the 'input' group "
                    "(NixOS: users.users.<name>.extraGroups = [ \"input\" ];) and re-login.")
        self.mouse_on = True
        self.input_mon = Gio.File.new_for_path("/dev/input").monitor_directory(
            Gio.FileMonitorFlags.NONE, None)
        self.input_mon.connect("changed", self._on_input_dir)
        if not self.devices:
            log("no mouse with a right button yet; waiting for one to appear")
        return None

    def _add_mouse(self, path):
        if path in self.devices:
            return "known"
        try:
            dev = self._evdev.InputDevice(path)
        except PermissionError:
            return "denied"
        except OSError:
            return "gone"
        if self._ecodes.BTN_RIGHT not in dev.capabilities().get(self._ecodes.EV_KEY, []):
            dev.close()
            return "not a mouse"
        wid = GLib.io_add_watch(dev.fd, GLib.PRIORITY_DEFAULT,
                                GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR,
                                self._on_mouse_ready, dev)
        self.devices[path] = (dev, wid)
        return "added"

    def _on_input_dir(self, _mon, f, _other, event):
        name = f.get_basename() or ""
        if not name.startswith("event"):
            return
        if event in (Gio.FileMonitorEvent.CREATED, Gio.FileMonitorEvent.ATTRIBUTE_CHANGED):
            path = f.get_path()
            # udev sets the node's permissions just after it appears
            GLib.timeout_add(300, lambda: (self._add_mouse(path), False)[1])

    def _on_mouse_ready(self, _fd, _cond, dev):
        try:
            for ev in dev.read():
                if ev.type == self._ecodes.EV_KEY and ev.code == self._ecodes.BTN_RIGHT:
                    # tracked per device so one node's state can't mask another's
                    if ev.value != 0:
                        self.pressed.add(dev.path)
                    else:
                        self.pressed.discard(dev.path)
                    self.update_visibility()
        except BlockingIOError:
            pass
        except OSError:  # device unplugged
            self.devices.pop(dev.path, None)
            self.pressed.discard(dev.path)
            try:
                dev.close()
            except OSError:
                pass
            self.update_visibility()
            return False
        return True

    # ---- tray
    def _start_tray(self):
        try:
            self.tray = Tray(self)
        except GLib.Error as e:
            log(f"tray: {e.message}")


def main():
    sys.exit(Crosshair().run(sys.argv))


if __name__ == "__main__":
    main()
