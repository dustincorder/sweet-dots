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
                    self.assertEqual(set(center['widgets']), {'calendar', 'title', 'notifications'})
                    self.assertEqual(center[f'control-center-margin-{position}'], 49)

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

    def test_capture_routes_region_and_full_to_satty(self):
        source = (ROOT / 'dotfiles/.config/niri/scripts/capture.sh.tmpl').read_text()
        self.assertIn('slurp', source)
        self.assertIn('satty --filename -', source)
        self.assertIn('"${1:-region}"', source)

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

    def test_panel_stops_after_three_rapid_failures_and_logs_exit(self):
        panel = load('panel')
        with patch.object(panel, 'running', return_value=[]), patch.object(panel.time, 'sleep'), \
             patch.object(panel.subprocess, 'run', return_value=subprocess.CompletedProcess(['waybar'], -11)) as launch:
            panel.supervise()
        self.assertEqual(launch.call_count, 3)
        log = (self.home / '.local/state/sweet-dots/waybar.log').read_text()
        self.assertIn('Waybar exited: -11', log)
        self.assertIn('three rapid failures', log)


if __name__ == '__main__':
    unittest.main()
