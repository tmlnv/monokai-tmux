# Monokai Tmux

A Tmux theme based on the Monokai color scheme.
Features three variants: Classic, Pro, and Spectrum.

Forked from [tokyo-night-tmux](https://github.com/janoamaral/tokyo-night-tmux)
and adapted to use Monokai color palettes.

## Requirements

- [Patched Nerd Fonts](https://github.com/ryanoasis/nerd-fonts) (v3 or higher)
- Bash 4.2 or newer

## Recommended Dependencies

- Noto Sans Symbols 2
- bc
- jq
- gh/glab
- playerctl (Linux) or nowplaying-cli (macOS)

## Installation

### Using TPM (Tmux Plugin Manager)

Add the plugin to your `.tmux.conf`:

```tmux
set -g @plugin "tmlnv/monokai-tmux"
```

Then press `prefix + I` to fetch the plugin.

## Configuration

### Theme Variants

```tmux
set -g @monokai-tmux_theme 'classic'    # Options: classic, pro, spectrum
set -g @monokai-tmux_transparent 1    # Enable transparent background
```

### Number Styles

```tmux
set -g @monokai-tmux_window_id_style digital
set -g @monokai-tmux_pane_id_style hsquare
set -g @monokai-tmux_zoom_id_style dsquare
```

### Widgets

```tmux
set -g @monokai-tmux_show_datetime 1
set -g @monokai-tmux_show_music 1
set -g @monokai-tmux_show_netspeed 1
set -g @monokai-tmux_show_path 1
set -g @monokai-tmux_show_battery_widget 1
set -g @monokai-tmux_show_hostname 1
```

Git status is local-only: ahead and behind counts use the locally cached
upstream ref, so refresh it yourself with `git fetch` when needed. Set
`@monokai-tmux_show_git` to `0` to hide the widget. GitHub and GitLab API
polling is separate and off by default; set `@monokai-tmux_show_wbg` to `1`
to enable it. It requires `gh` or `glab`, respectively.

### Flat status bar

The default layout is unchanged. Choose `flat` for square directory, Git,
CPU, and network segments. Metrics are hidden below `120` client columns by
default; set `@monokai-tmux_metrics_min_width` to `0` to show them at any
width.

```tmux
set -g @monokai-tmux_right_style flat
set -g @monokai-tmux_show_path 1
set -g @monokai-tmux_show_netspeed 1
set -g @monokai-tmux_show_cpu 1
set -g @monokai-tmux_metrics_min_width 120
set -g @plugin 'tmux-plugins/tmux-cpu'
```

For CPU, declare `tmux-cpu` **after** `monokai-tmux` in TPM so it can fill in
the CPU percentage. The directory uses its basename in the flat layout and
a home-relative path in the default layout. Override either with
`@monokai-tmux_path_format` (`basename`, `relative`, or `full`).
Network rates use the difference between samples taken on status refresh.
`@monokai-tmux_netspeed_refresh` sets the minimum interval in seconds
(default `1`); faster redraws reuse the last reading. The first sample or a
reset counter displays zero until another sample is available.

### Window titles

Titles are unlimited by default. A positive width caps the title in display
columns, including the ellipsis but excluding icons, numbers, and the suffix.
The optional suffix takes a tmux format evaluated for each window:

```tmux
set -g @monokai-tmux_window_title_width 25
set -g @monokai-tmux_window_suffix '#{?@workmux_status, #{@workmux_status},}'
```

Reload the theme after changing these options.

## Features

- Local and web-based git stats
- Remote branch sync indicator
- Terminal icons
- Prefix highlight
- Now Playing status bar
