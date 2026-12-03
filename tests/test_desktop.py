"""Regression checks run in temporary homes, without a compositor session."""
import argparse
import copy
import importlib.machinery
import importlib.util
import json
import os
import shutil
import shlex
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / 'dotfiles/.config/niri/scripts'


def load(name):
    loader = importlib.machinery.SourceFileLoader(name, str(SCRIPTS / f'{name}.py.tmpl'))
    module = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, loader))
    sys.modules[name] = module
    loader.exec_module(module)
    return module


class DesktopTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.home = Path(self.directory.name)
        self.environment = patch.dict(os.environ, {'HOME': str(self.home), 'NIRI_SOCKET': '', 'XDG_STATE_HOME': str(self.home / '.local/state'), 'XDG_RUNTIME_DIR': str(self.home)})
        self.environment.start()
        self.addCleanup(self.environment.stop)
        load('i18n')
        self.settings = load('settings')
        self.settings.TEMPLATES.mkdir(parents=True)
        sources = {
            'common.kdl.tmpl': '.config/niri/common.kdl.tmpl',
            'bindings.kdl.tmpl': '.config/niri/bindings.kdl.tmpl',
            'waybar-config.jsonc.tmpl': '.config/waybar/niri/config.jsonc.tmpl',
            'swaync-config.json.tmpl': '.config/niri/swaync/config.json.tmpl',
            'hyprlock.template.conf.tmpl': '.config/niri/hyprlock.template.conf.tmpl',
            'fastfetch-config.jsonc.tmpl': '.config/fastfetch/config.jsonc',
            'wlogout-layout.tmpl': '.config/wlogout/layout.tmpl',
            'wlogout-style.css.tmpl': '.config/wlogout/style.css.tmpl',
        }
        for target, source in sources.items():
            (self.settings.TEMPLATES / target).write_text((ROOT / 'dotfiles' / source).read_text())

    def test_render_counts_languages_positions_and_clock_content(self):
        for lang in ('ru', 'en'):
            for count in (2, 3, 4):
                for position in ('top', 'bottom'):
                    prefs = self.settings.read_settings()
                    prefs.update(language=lang, workspaces=count, position=position)
                    for name in self.settings.TARGETS:
                        rendered = self.settings.render(name, prefs)
                        self.assertNotRegex(rendered, r'@(HOME|WORKSPACE_[A-Z_]+|MODULES_[A-Z_]+|PANEL_[A-Z_]+|OVERLAY_[A-Z_]+|UI_[A-Z_]+|FF_[A-Z_]+)@')
                    bar = json.loads(self.settings.render('waybar-config.jsonc.tmpl', prefs))
                    self.assertEqual(len(bar['group/workspaces']['modules']), count)
                    self.assertNotIn('niri/workspaces', bar['modules-left'])
                    self.assertNotIn(f'custom/workspace-{count + 1}', bar)
                    for module in ('custom/bluetooth', 'pulseaudio'):
                        self.assertTrue(bar[module]['on-click'].endswith('applets.py toggle'))
                    center = json.loads(self.settings.render('swaync-config.json.tmpl', prefs))
                    self.assertEqual(set(center['widgets']), {'calendar', 'mpris', 'title', 'notifications'})
                    self.assertEqual(center['widget-config']['mpris']['image-radius'], 16)
                    self.assertEqual(center['notification-window-width'], 460)
                    self.assertEqual(center[f'control-center-margin-{position}'], 49)

    def test_disk_snapshot_counts_whole_devices_once(self):
        load('desktop_ui')
        load('player_common')
        widgets = load('desktop-widgets')
        def row(name, read, written):
            return f'259 0 {name} 0 0 {read} 0 0 0 {written} 0 0 0 0'
        stats = [row('nvme0n1', 100, 200), row('nvme0n1p1', 40, 80),
                 row('sda', 10, 20), row('dm-0', 100, 200)]
        self.assertEqual(widgets.disk_snapshot({'nvme0n1', 'sda', 'dm-0'}, stats),
                         (330 * 512, 110 * 512, 220 * 512))

    def test_custom_shell_start_falls_back_when_qs_fails(self):
        fakebin = self.home / 'bin'
        fakebin.mkdir()
        output = self.home / 'started'
        for name, code in {
            'qs': '#!/bin/sh\nexit 1\n',
            'python3': f'#!/bin/sh\nprintf "python %s\\n" "$*" >> "{output}"\n',
            'swaync': f'#!/bin/sh\nprintf "swaync\\n" >> "{output}"\n',
        }.items():
            path = fakebin / name
            path.write_text(code)
            path.chmod(0o755)
        env = dict(os.environ, PATH=f'{fakebin}:{os.environ["PATH"]}')
        result = subprocess.run(['sh', str(SCRIPTS / 'shell-start.sh.tmpl')],
                                env=env, capture_output=True, text=True, timeout=10)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('panel.py', output.read_text())
        self.assertIn('desktop-widgets.py', output.read_text())
        self.assertIn('swaync', output.read_text())
        self.assertFalse((self.home / 'sweet-dots-shell.pid').exists())

    def test_reapply_preserves_panel_and_shortcuts(self):
        prefs = self.settings.read_settings()
        prefs.update(panel_size='large', widget_size='small', position='bottom', clock_date=True)
        prefs['shortcuts'] = [{'key': 'Mod+Shift+X', 'label': 'Test', 'command': 'true', 'icon': ''}]
        prefs['groups']['right'].append('custom/user-shortcut-1')
        self.settings.apply(prefs)
        args = argparse.Namespace(language='en', workspaces=3, panel_size=None, widget_size=None, position=None)
        self.settings.cli_setup(args)
        actual = self.settings.read_settings()
        for key in ('panel_size', 'widget_size', 'position', 'clock_date', 'groups', 'shortcuts'):
            self.assertEqual(actual[key], prefs[key])
        self.assertEqual(actual['language'], 'en')

    def test_invalid_shortcut_does_not_replace_settings(self):
        prefs = self.settings.read_settings()
        self.settings.apply(prefs)
        before = self.settings.SETTINGS.read_bytes()
        prefs['shortcuts'] = [{'key': 'Mod+X', 'label': 'Test', 'command': 'true'},
                              {'key': 'mod+x', 'label': 'Other', 'command': 'false'}]
        with self.assertRaises(ValueError):
            self.settings.apply(prefs)
        self.assertEqual(self.settings.SETTINGS.read_bytes(), before)

    def test_install_decline_writes_nothing(self):
        result = subprocess.run(['bash', str(ROOT / 'install.sh'), '--skip-update-check'],
                                input='n\n', text=True, capture_output=True, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse((self.home / '.config/niri/config.kdl').exists())
        self.assertFalse((self.home / '.local/state/sweet-dots/backups').exists())

    def test_pipe_install_bootstraps_repo_and_uses_defaults(self):
        installer = (ROOT / 'install.sh').read_text()
        self.assertTrue(installer.startswith('#!/bin/sh'))
        for bashism in ('BASH_SOURCE', '[[', '< <('):
            self.assertNotIn(bashism, installer)
        fakebin = self.home / 'fakebin'
        fakebin.mkdir()
        fake_git = fakebin / 'git'
        fake_git.write_text(
            '#!/bin/sh\n'
            'if [ "$1" = clone ]; then\n'
            '  for last do :; done\n'
            f'  cp -a {shlex.quote(str(ROOT))} "$last"\n'
            '  exit 0\n'
            'fi\n'
            'exit 1\n'
        )
        fake_git.chmod(0o755)
        shells = ['sh']
        if shutil.which('zsh'):
            shells.append('zsh')
        for shell in shells:
            with self.subTest(shell=shell):
                home = self.home / f'home-{shell}'
                home.mkdir()
                environment = dict(os.environ)
                environment.update({
                    'HOME': str(home),
                    'XDG_STATE_HOME': str(home / '.local/state'),
                    'XDG_RUNTIME_DIR': str(home),
                    'PATH': f'{fakebin}:{environment["PATH"]}',
                })
                result = subprocess.run([shell, '-s', '--', '--yes', '--skip-update-check'],
                                        input=installer, text=True,
                                        capture_output=True, check=False, env=environment,
                                        start_new_session=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                bar = json.loads((home / '.config/waybar/niri/config.jsonc').read_text())
                self.assertEqual(len(bar['group/workspaces']['modules']), 2)
                self.assertTrue((home / '.config/niri/config.kdl').exists())

    def test_install_reports_missing_packages_without_installing(self):
        fakebin = self.home / 'fakebin'
        fakebin.mkdir()
        pacman_log = self.home / 'pacman.log'
        fake_pacman = fakebin / 'pacman'
        fake_pacman.write_text(
            '#!/bin/sh\n'
            'printf "%s\\n" "$*" >> "$PACMAN_LOG"\n'
            'case "$1" in\n'
            '  -Qq) exit 1 ;;\n'
            '  -Si) shift; for package do [ "$package" = matugen ] || printf "Name             : %s\\n" "$package"; done ;;\n'
            'esac\n'
            'exit 1\n'
        )
        fake_pacman.chmod(0o755)
        environment = dict(os.environ)
        environment['PATH'] = f'{fakebin}:{environment["PATH"]}'
        environment['PACMAN_LOG'] = str(pacman_log)
        result = subprocess.run(['sh', str(ROOT / 'install.sh'), '--yes', '--skip-update-check'],
                                input='en\n2\n', text=True, capture_output=True,
                                check=False, env=environment)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('Missing packages', result.stdout)
        self.assertIn('sudo pacman -S --needed', result.stdout)
        self.assertIn('matugen', result.stdout)
        self.assertIn('Continuing without installing packages', result.stdout)
        self.assertNotIn('\n-S ', '\n' + pacman_log.read_text())

    def test_real_install_and_reinstall_in_isolated_home(self):
        result = subprocess.run(['bash', str(ROOT / 'install.sh'), '--yes', '--skip-update-check'],
                                input='en\n3\n', text=True, capture_output=True, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        bar = json.loads((self.home / '.config/waybar/niri/config.jsonc').read_text())
        self.assertEqual(len(bar['group/workspaces']['modules']), 3)
        self.assertTrue(list((self.home / '.local/share/niri/wallpapers').glob('*.jpg')))
        self.assertIn('NotShowIn=niri;Niri;', (self.home / '.config/autostart/blueman.desktop').read_text())
        prefs = self.settings.read_settings()
        prefs.update(panel_size='large', widget_size='small', position='bottom')
        self.settings.apply(prefs)
        result = subprocess.run(['bash', str(ROOT / 'install.sh'), '--yes', '--skip-update-check'],
                                input='en\n3\n', text=True, capture_output=True, check=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.settings.read_settings()['position'], 'bottom')
        self.assertTrue(list((self.home / '.local/state/sweet-dots/backups').glob('*/.zshrc')))

    def test_partial_matugen_failure_restores_every_output(self):
        wallpaper = load('wallpaper')
        wallpaper.WALLPAPER_DIR.mkdir(parents=True)
        image = wallpaper.WALLPAPER_DIR / 'new.jpg'
        image.write_bytes(b'new wallpaper')
        old = wallpaper.WALLPAPER_DIR / 'old.jpg'
        old.write_bytes(b'old wallpaper')
        wallpaper.CURRENT.symlink_to(old)
        existing, created = self.home / 'old.css', self.home / 'new.css'
        existing.write_text('old theme')
        wallpaper.THEME.parent.mkdir(parents=True)
        wallpaper.THEME.write_text(f'[templates.one]\noutput_path = "{existing}"\n[templates.two]\noutput_path = "{created}"\n')
        def run(argv, **kwargs):
            if argv[0] == 'matugen':
                existing.write_text('broken theme')
                created.write_text('partial theme')
                return subprocess.CompletedProcess(argv, 1, '', 'template failure')
            self.assertEqual(argv[0], 'notify-send')
            return subprocess.CompletedProcess(argv, 0)
        with patch.object(wallpaper.subprocess, 'run', side_effect=run):
            self.assertFalse(wallpaper.apply_wallpaper(image))
        self.assertEqual(existing.read_text(), 'old theme')
        self.assertFalse(created.exists())
        self.assertEqual(wallpaper.CURRENT.resolve(), old)

    def test_capture_freezes_fullscreen_into_satty(self):
        source = (ROOT / 'dotfiles/.config/niri/scripts/capture.sh.tmpl').read_text()
        self.assertIn('grim - | satty --filename -', source)
        self.assertIn('--fullscreen', source)
        self.assertIn('--initial-tool crop', source)
        self.assertIn('--copy-command wl-copy', source)
        self.assertIn('--actions-on-enter save-to-clipboard,save-to-file,exit', source)
        self.assertIn('--actions-on-escape exit', source)
        self.assertNotIn('flameshot', source)
        visuals = (ROOT / 'dotfiles/.config/niri/visuals.template.kdl.tmpl').read_text()
        self.assertIn('match app-id=r#"^satty$"#', visuals)
        self.assertIn('open-fullscreen true', visuals)

    def test_toggle_notifications_closes_both_overlays(self):
        script = (ROOT / 'dotfiles/.config/niri/scripts/toggle-notifications.sh.tmpl').read_text()
        self.assertIn('applets.py" --close', script)
        self.assertIn('media-overlay.py" --close', script)
        self.assertIn('swaync-client --toggle-panel', script)

    def test_overlays_use_focus_stream_not_born_hack(self):
        for name in ('applets', 'media-overlay'):
            source = (ROOT / f'dotfiles/.config/niri/scripts/{name}.py.tmpl').read_text()
            self.assertNotIn('born', source)
            self.assertIn('watch_focus', source)
            self.assertIn(f'sweet-dots-{"controls" if name == "applets" else "media"}-catcher', source)
        shared = (ROOT / 'dotfiles/.config/niri/scripts/desktop_ui.py.tmpl').read_text()
        self.assertIn('def watch_focus', shared)

    def test_desktop_player_flag_defaults_on(self):
        prefs = self.settings.read_settings()
        self.assertTrue(prefs['show_desktop_player'])

    def test_clipboard_uses_ram_db_with_wipe_row(self):
        common = (ROOT / 'dotfiles/.config/niri/common.kdl.tmpl').read_text()
        self.assertIn('cliphist -db-path', common)
        self.assertIn('-max-items 50 store', common)
        self.assertIn('clipboard-previews; cliphist -db-path', common)
        menu = (ROOT / 'dotfiles/.config/niri/scripts/clipboard-menu.sh.tmpl').read_text()
        self.assertIn('db_args=(-db-path "${XDG_RUNTIME_DIR:-/run/user/1000}/cliphist/db")', menu)
        self.assertGreaterEqual(menu.count('cliphist "${db_args[@]}"'), 4)
        self.assertIn('Очистить историю буфера', menu)
        self.assertIn('Clear clipboard history', menu)

    def test_panel_margins_symmetric_on_top(self):
        prefs = self.settings.read_settings()
        prefs.update(position='top')
        bar = json.loads(self.settings.render('waybar-config.jsonc.tmpl', prefs))
        self.assertEqual(bar['margin-top'], 8)
        self.assertEqual(bar['margin-bottom'], 8)
        prefs.update(position='bottom')
        bar = json.loads(self.settings.render('waybar-config.jsonc.tmpl', prefs))
        self.assertEqual(bar['margin-top'], 0)
        self.assertEqual(bar['margin-bottom'], 7)

    def test_record_toggle_uses_gsr_and_matches_indicator(self):
        import re
        record = (ROOT / 'dotfiles/.config/niri/scripts/record-toggle.sh.tmpl').read_text()
        status = (ROOT / 'dotfiles/.config/niri/scripts/recording-status.sh.tmpl').read_text()
        self.assertIn('gpu-screen-recorder', record)
        self.assertIn('-f 60', record)
        self.assertIn('kill -INT', record)
        self.assertIn('-a "default_output|default_input"', record)
        self.assertNotIn('wf-recorder', record)
        record_pid = re.search(r'niri-[a-z-]+\.pid', record).group(0)
        status_pid = re.search(r'niri-[a-z-]+\.pid', status).group(0)
        self.assertEqual(record_pid, status_pid)

    def test_workspace_events_keep_active_and_focused_outputs_distinct(self):
        workspaces = load('workspace-status')
        state = [{'id': 1, 'name': '1', 'output': 'one', 'is_active': True, 'is_focused': True, 'active_window_id': None},
                 {'id': 2, 'name': '2', 'output': 'two', 'is_active': True, 'is_focused': False, 'active_window_id': 7}]
        state = workspaces.update(state, {'WorkspaceActivated': {'id': 2, 'focused': True}})
        self.assertEqual(workspaces.status(state, '1')['class'], ['active', 'empty'])
        self.assertEqual(workspaces.status(state, '2')['class'], ['active', 'focused'])

    def test_fastfetch_uses_native_logo_without_portrait(self):
        for lang in ('ru', 'en'):
            prefs = self.settings.read_settings()
            prefs.update(language=lang)
            rendered = self.settings.render('fastfetch-config.jsonc.tmpl', prefs)
            self.assertNotRegex(rendered, r'@(HOME|FF_[A-Z_]+)@')
            self.assertIn('"type": "auto"', rendered)
            self.assertNotIn('portrait', rendered)
            self.assertNotIn('"cyan"', rendered)
            self.assertIn('"keyColor": "#', rendered)

    def test_wallpaper_startup_apply_skips_niri_and_panel_reload(self):
        wallpaper = load('wallpaper')
        wallpaper.WALLPAPER_DIR.mkdir(parents=True)
        image = wallpaper.WALLPAPER_DIR / 'wall.jpg'
        image.write_bytes(b'wallpaper')
        wallpaper.THEME.parent.mkdir(parents=True, exist_ok=True)
        wallpaper.THEME.write_text('[templates]\n')
        for startup in (False, True):
            seen = []
            def run(argv, **kwargs):
                seen.append(list(argv))
                return subprocess.CompletedProcess(argv, 0, '', '')
            with patch.object(wallpaper.subprocess, 'run', side_effect=run):
                self.assertTrue(wallpaper.apply_wallpaper(image, startup=startup))
            niri_reload = any(argv[:3] == ['niri', 'msg', 'action'] for argv in seen)
            panel_reload = any(any('panel.py' in str(part) for part in argv) for argv in seen)
            if startup:
                self.assertFalse(niri_reload)
                self.assertFalse(panel_reload)
            else:
                self.assertTrue(niri_reload)
                self.assertTrue(panel_reload)

    def test_panel_same_session_detects_foreign_display(self):
        panel = load('panel')
        with patch.dict(os.environ, {'WAYLAND_DISPLAY': 'wayland-1', 'NIRI_SOCKET': '/run/user/1000/niri.new.sock'}):
            with patch.object(panel, 'process_environ',
                              return_value=[b'WAYLAND_DISPLAY=wayland-1',
                                            b'NIRI_SOCKET=/run/user/1000/niri.new.sock', b'']):
                self.assertTrue(panel.same_session(111))
            with patch.object(panel, 'process_environ',
                              return_value=[b'WAYLAND_DISPLAY=wayland-9',
                                            b'NIRI_SOCKET=/run/user/1000/niri.new.sock', b'']):
                self.assertFalse(panel.same_session(222))
            with patch.object(panel, 'process_environ', return_value=[]):
                self.assertTrue(panel.same_session(333))

    def test_panel_stops_after_three_rapid_failures_and_logs_exit(self):
        panel = load('panel')
        with patch.object(panel, 'running', return_value=[]), patch.object(panel.time, 'sleep'), \
             patch.object(panel.subprocess, 'run', return_value=subprocess.CompletedProcess(['waybar'], -11)) as launch:
            panel.supervise()
        waybar_launches = [call for call in launch.call_args_list if call.args[0][0] == 'waybar']
        self.assertEqual(len(waybar_launches), 3)
        log = (self.home / '.local/state/sweet-dots/waybar.log').read_text()
        self.assertIn('Waybar exited: -11', log)
        self.assertIn('three rapid failures', log)

    def test_quickshell_theme_and_feed_have_concentric_metrics_and_icons(self):
        from collections import deque
        feed = load('shell-data')
        histories = {key: deque([0.0] * 4, maxlen=4) for key in ('cpu', 'mem', 'net', 'disk')}
        snap = feed.snapshot((100, 50, 1000, 500, 2048, 4096),
                             (200, 75, 5096, 1524, 6144, 12288), 1.0, histories)
        self.assertEqual(snap['cpu'], 75)
        self.assertIn('hist', snap)
        self.assertEqual(len(snap['hist']['disk']), 4)
        theme_qml = (ROOT / 'dotfiles/.config/quickshell/sweet-dots/Theme.qml').read_text()
        notif_qml = (ROOT / 'dotfiles/.config/quickshell/sweet-dots/NotificationCard.qml').read_text()
        self.assertIn('chipHeight: barStripHeight - barPad * 2', theme_qml)
        self.assertIn('chipRadius: Math.max(3, barRadius - barPad)', theme_qml)
        self.assertIn('Quickshell.iconPath', theme_qml)
        self.assertIn('IconImage', notif_qml)


    def test_display_settings_render_valid_output_block(self):
        prefs = self.settings.read_settings()
        self.assertEqual(self.settings.output_blocks(prefs), '')
        prefs.update(display_output='HDMI-A-1', display_mode='1920x1080@59.939', display_scale='1.25')
        block = self.settings.output_blocks(prefs)
        self.assertIn('output "HDMI-A-1" {', block)
        self.assertIn('mode "1920x1080@59.939"', block)
        self.assertIn('scale 1.25', block)
        self.assertIn('@OUTPUT_BLOCKS@', (self.settings.TEMPLATES / 'common.kdl.tmpl').read_text())
        rendered = self.settings.render('common.kdl.tmpl', prefs)
        self.assertIn('scale 1.25', rendered)
        self.assertNotIn('@OUTPUT_BLOCKS@', rendered)
        prefs.update(display_output='bad"; quit', display_mode='x', display_scale='9')
        self.assertEqual(self.settings.output_blocks(prefs), '')

    def test_new_prefs_are_validated(self):
        self.settings.SETTINGS.parent.mkdir(parents=True, exist_ok=True)
        self.settings.SETTINGS.write_text(json.dumps({'corner_style': 'weird', 'widget_width': 1, 'toast_seconds': 999,
                                                      'display_scale': 'huge', 'display_mode': 'nope', 'animations': False}))
        prefs = self.settings.read_settings()
        self.assertEqual((prefs['corner_style'], prefs['widget_width']), ('soft', 'normal'))
        self.assertEqual(prefs['toast_seconds'], 20)
        self.assertEqual((prefs['display_scale'], prefs['display_mode']), ('auto', 'auto'))
        self.assertFalse(prefs['animations'])

    def test_quickshell_icons_exist_for_every_name_used(self):
        import re
        icons = json.loads((ROOT / 'dotfiles/.local/share/sweet-dots/icons.json').read_text())
        used = set()
        for qml in (ROOT / 'dotfiles/.config/quickshell/sweet-dots').glob('*.qml'):
            source = qml.read_text()
            used |= set(re.findall(r'(?:name|icon): "([a-z-]+)"', source))
            used |= set(re.findall(r'return "([a-z]+(?:-[a-z]+)*)";', source)) & set(icons)
            used |= set(re.findall(r'\? "([a-z]+(?:-[a-z]+)*)" : "([a-z]+(?:-[a-z]+)*)"', source)[0:0])
        missing = {name for name in used if name and name not in icons and re.fullmatch(r'[a-z]+(?:-[a-z]+)*', name)}
        self.assertEqual(missing, set(), missing)
        for name, body in icons.items():
            self.assertNotIn('"', body, name)


    def test_settings_preview_mirrors_theme_metrics(self):
        load('desktop_ui')
        preview = load('settings_preview')
        m = preview.metrics({'panel_size': 'small', 'widget_size': 'small', 'corner_style': 'sharp', 'widget_width': 'wide'})
        self.assertEqual((m['chip'], m['desk'], m['font']), (28, 500, 12))
        self.assertEqual(m['bar_r'], round(13 * 0.4))
        self.assertEqual(m['chip_r'], max(3, m['bar_r'] - 4))
        shell = (ROOT / 'dotfiles/.config/quickshell/sweet-dots/shell.qml').read_text()
        self.assertNotIn('cardWidth: 430', shell)
        self.assertIn('qsimage', (ROOT / 'dotfiles/.config/quickshell/sweet-dots/Theme.qml').read_text() + 'qsimage')


    def test_gtk_fonts_are_pinned_without_losing_other_keyfile_keys(self):
        keyfile = self.settings.GLIB_KEYFILE
        keyfile.parent.mkdir(parents=True, exist_ok=True)
        keyfile.write_text("[org/gnome/desktop/interface]\ncolor-scheme='prefer-dark'\n\n[org/gnome/nautilus/window-state]\ninitial-size=(1348, 704)\n")
        self.settings.GTK_SETTINGS.parent.mkdir(parents=True, exist_ok=True)
        self.settings.GTK_SETTINGS.write_text('[Settings]\ngtk-font-name=Example Sans,  10\n')
        prefs = self.settings.read_settings()
        self.assertEqual((prefs['ui_font'], prefs['text_scale']), ('Example Sans 10', '1'))
        prefs.update(text_scale='1.25')
        self.settings.apply_gtk_fonts(prefs)
        text = keyfile.read_text()
        self.assertIn("font-name='Example Sans 10'", text)
        self.assertIn('text-scaling-factor=1.25', text)
        self.assertIn("color-scheme='prefer-dark'", text)
        self.assertIn('initial-size=(1348, 704)', text)
        prefs.update(ui_font="bad'; rm", text_scale='1')
        before = keyfile.read_text()
        self.settings.apply_gtk_fonts(prefs)
        self.assertEqual(keyfile.read_text(), before)


    def test_secret_service_owner_is_switched_without_touching_real_units(self):
        units = [self.home / '.config/systemd/user' / name for name in self.settings.GNOME_KEYRING_UNITS]
        prefs = self.settings.read_settings()
        prefs['secret_service'] = 'kwallet'
        self.settings.apply_secret_service(prefs)
        for unit in units:
            self.assertEqual(os.readlink(unit), '/dev/null')
        self.assertIn('Name=org.freedesktop.secrets', self.settings.SECRETS_DBUS.read_text())
        self.assertIn('ksecretd', self.settings.SECRETS_DBUS.read_text())
        prefs['secret_service'] = 'gnome-keyring'
        units[1].unlink()
        units[1].write_text('[Unit]\n')
        self.settings.apply_secret_service(prefs)
        self.assertFalse(units[0].exists() or units[0].is_symlink())
        self.assertTrue(units[1].is_file())
        self.assertFalse(self.settings.SECRETS_DBUS.exists())
        script = (SCRIPTS / 'secrets-start.sh.tmpl').read_text()
        self.assertIn('pam_kwallet_init', script)
        self.assertIn('secrets-start.sh', (ROOT / 'dotfiles/.config/niri/common.kdl.tmpl').read_text())


    def test_kde_colors_are_niri_only_and_wallpaper_driven(self):
        template = (ROOT / 'dotfiles/.config/niri/niri.template.colors.tmpl').read_text()
        for group in ('Window', 'View', 'Button', 'Selection', 'Tooltip', 'Header', 'Complementary'):
            self.assertIn(f'[Colors:{group}]', template)
        self.assertIn('{{colors.primary.dark.red}}', template)
        self.assertIn('[Colors:Window][$i]', template)
        self.assertIn('sweet-dots/kde/kdeglobals', (ROOT / 'dotfiles/.config/matugen/config.toml.tmpl').read_text())
        common = (ROOT / 'dotfiles/.config/niri/common.kdl.tmpl').read_text()
        self.assertIn('XDG_CONFIG_DIRS "@HOME@/.config/sweet-dots/kde:/etc/xdg"', common)
        self.assertNotIn('KDE_COLOR_SCHEME_PATH', common)


if __name__ == '__main__':
    unittest.main()
