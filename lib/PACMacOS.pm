package PACMacOS;

###############################################################################
# This file is part of Ásbrú Connection Manager
#
# Copyright (C) 2017-2022 Ásbrú Connection Manager team (https://asbru-cm.net)
#
# Ásbrú Connection Manager is free software: you can redistribute it and/or
# modify it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# Ásbrú Connection Manager is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with Ásbrú Connection Manager.
# If not, see <http://www.gnu.org/licenses/gpl-3.0.html>.
###############################################################################

# macOS specific helpers: external RDP/VNC clients and the login Keychain.
# Every function is safe to call on other platforms (it returns undef/0).

use utf8;
binmode STDOUT,':utf8';
binmode STDERR,':utf8';

use strict;
use warnings;

use Exporter 'import';
use POSIX ();
our @EXPORT_OK = qw(
    isMac
    macRDPClient macWindowsApp macWriteRDPFile
    macVNCURL
    macKeychainAvailable macKeychainGet macKeychainSet macKeychainDelete
);

sub isMac { return $^O eq 'darwin'; }

sub _which {
    my $bin = shift;
    foreach my $dir (split(/:/, $ENV{'PATH'} // '')) {
        return "$dir/$bin" if -x "$dir/$bin";
    }
    return undef;
}

###################################################################
# RDP

# Microsoft "Windows App" (formerly "Microsoft Remote Desktop")
sub macWindowsApp {
    return undef unless isMac();
    foreach my $app ('/Applications/Windows App.app', '/Applications/Microsoft Remote Desktop.app',
                     "$ENV{'HOME'}/Applications/Windows App.app") {
        return $app if -d $app;
    }
    return undef;
}

# Best RDP client available on macOS:
#   ('freerdp', '/path/sdl-freerdp')  native FreeRDP SDL client, accepts xfreerdp options
#   ('windowsapp', '/Applications/Windows App.app')
#   () nothing usable
sub macRDPClient {
    return () unless isMac();
    foreach my $bin ('sdl3-freerdp', 'sdl-freerdp') {
        my $path = _which($bin);
        return ('freerdp', $path) if $path;
    }
    my $app = macWindowsApp();
    return ('windowsapp', $app) if $app;
    return ();
}

# Write a .rdp file for Windows App (only the user can read it).
# Windows App does not accept a password in .rdp files: it asks for it and can
# remember it in its own Keychain entry.
sub macWriteRDPFile {
    my %o = @_;
    my $file = $o{file} or return undef;
    my $port = $o{port} || 3389;
    my @lines = ("full address:s:$o{host}:$port");
    push(@lines, "username:s:$o{user}") if defined $o{user} && $o{user} ne '';
    push(@lines, 'screen mode id:i:' . ($o{fullscreen} ? 2 : 1));
    if ($o{width} && $o{height}) {
        push(@lines, "desktopwidth:i:$o{width}", "desktopheight:i:$o{height}");
    }
    push(@lines, 'prompt for credentials on client:i:1', 'dynamic resolution:i:1');
    my $old = umask(077);
    open(my $fh, '>:utf8', $file) or do { umask($old); return undef; };
    umask($old);
    print $fh join("\r\n", @lines), "\r\n";
    close($fh);
    return $file;
}

###################################################################
# VNC

sub _urlenc {
    my $s = shift // '';
    $s =~ s/([^A-Za-z0-9\-._~])/sprintf('%%%02X', ord($1))/ge;
    return $s;
}

# vnc:// URL for the built-in Screen Sharing application
sub macVNCURL {
    my %o = @_;
    my $auth = '';
    if (defined $o{pass} && $o{pass} ne '') {
        $auth = _urlenc($o{user} // '') . ':' . _urlenc($o{pass}) . '@';
    } elsif (defined $o{user} && $o{user} ne '') {
        $auth = _urlenc($o{user}) . '@';
    }
    my $port = $o{port} ? ":$o{port}" : '';
    return "vnc://$auth$o{host}$port";
}

###################################################################
# Single instance (GApplication uniqueness needs D-Bus, missing on macOS)

sub macInstanceSocketPath {
    my $cfg_dir = shift;
    my $path = "$cfg_dir/tmp/asbru-instance.sock";
    if (length($path) > 100) {
        # sun_path is limited to 104 bytes on macOS
        require Digest::SHA;
        $path = ($ENV{'TMPDIR'} // '/tmp/') . "asbru-$<-" . substr(Digest::SHA::sha1_hex($cfg_dir), 0, 12) . '.sock';
        $path =~ s#//#/#g;
    }
    return $path;
}

# Send "command|argument" to the running instance. Returns 1 when one answered.
sub macSendToInstance {
    my ($cfg_dir, $msg) = @_;
    require IO::Socket::UNIX;
    require Socket;
    my $sock = IO::Socket::UNIX->new(Type => Socket::SOCK_STREAM(), Peer => macInstanceSocketPath($cfg_dir)) or return 0;
    print $sock "$msg\n";
    close $sock;
    return 1;
}

###################################################################
# Keychain (login keychain, generic passwords)

our $KEYCHAIN_SERVICE = 'Ásbrú Connection Manager';
my $SECURITY = '/usr/bin/security';

sub macKeychainAvailable {
    return isMac() && -x $SECURITY;
}

# Run /usr/bin/security without a shell, so secrets never appear in a shell command line
sub _security {
    my @args = @_;
    my $pid = open(my $fh, '-|');
    return (undef, 1) unless defined $pid;
    if (!$pid) {
        open(STDERR, '>', '/dev/null');
        exec($SECURITY, @args) or POSIX::_exit(127);
    }
    local $/;
    my $out = <$fh>;
    close($fh);
    return ($out, $? >> 8);
}

sub macKeychainGet {
    my ($account) = @_;
    return undef unless macKeychainAvailable() && defined $account;
    my ($out, $rc) = _security('find-generic-password', '-s', $KEYCHAIN_SERVICE, '-a', $account, '-w');
    return undef if $rc != 0 || !defined $out;
    chomp $out;
    # Stored hex encoded (see macKeychainSet): `security -w` itself prints non ASCII data as hex
    if ($out =~ /^asbru-hex:([0-9a-f]*)$/) {
        $out = pack('H*', $1);
    }
    utf8::decode($out);
    return $out;
}

# -U updates an existing item. The secret is passed as an argument of an exec'd
# process (not through a shell). On macOS the arguments of a process are only
# visible to the same user and root.
sub macKeychainSet {
    my ($account, $secret, $label) = @_;
    return 0 unless macKeychainAvailable() && defined $account && defined $secret;
    my $s = $secret;
    utf8::encode($s) if utf8::is_utf8($s);
    $s = 'asbru-hex:' . unpack('H*', $s);
    my @args = ('add-generic-password', '-U', '-s', $KEYCHAIN_SERVICE, '-a', $account, '-w', $s);
    push(@args, '-l', $label) if $label;
    my (undef, $rc) = _security(@args);
    return $rc == 0;
}

sub macKeychainDelete {
    my ($account) = @_;
    return 0 unless macKeychainAvailable() && defined $account;
    my (undef, $rc) = _security('delete-generic-password', '-s', $KEYCHAIN_SERVICE, '-a', $account);
    return $rc == 0;
}

# "Start at login": a per-user LaunchAgent that opens the application bundle
# (found by its bundle identifier, so it keeps working if the app is moved).
our $MAC_BUNDLE_ID = 'org.asbru-cm.asbru';
sub macLoginItemPath {
    return "$ENV{HOME}/Library/LaunchAgents/$MAC_BUNDLE_ID.plist";
}

sub macLoginItemEnabled {
    return isMac() && -f macLoginItemPath();
}

sub macSetLoginItem {
    my ($enable) = @_;
    my $plist = macLoginItemPath();

    if (!$enable) {
        unlink($plist) if -f $plist;
        return 1;
    }
    my $dir = "$ENV{HOME}/Library/LaunchAgents";
    if (!-d $dir) {
        require File::Path;
        File::Path::make_path($dir);
    }
    open(my $fh, '>', $plist) or return 0;
    print $fh <<"PLIST";
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$MAC_BUNDLE_ID</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/open</string>
        <string>-b</string>
        <string>$MAC_BUNDLE_ID</string>
        <string>--args</string>
        <string>--no-splash</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>LimitLoadToSessionType</key>
    <string>Aqua</string>
</dict>
</plist>
PLIST
    close($fh);
    return 1;
}

# Embedded VNC viewer: GtkSocket/XEmbed does not exist on macOS, so VNC sessions are
# drawn inside the tab by the gtk-vnc widget (brew install gtk-vnc), loaded through
# GObject Introspection in the main process.
my $GTKVNC;
# Cmd+X/C/V/A in text fields. GDK reports the Command key as MOD2 (GTK's
# "primary" modifier), but the copy/paste bindings of GTK's text widgets only
# match META, so Cmd+V did nothing in entries. Bind every form. Call after Gtk3::init.
my $MAC_KEY_CSS = <<'CSS';
@binding-set asbru-mac-entry {
  bind "<Meta>x" { "cut-clipboard" () }; bind "<Mod2>x" { "cut-clipboard" () }; bind "<Mod2><Meta>x" { "cut-clipboard" () };
  bind "<Meta>c" { "copy-clipboard" () }; bind "<Mod2>c" { "copy-clipboard" () }; bind "<Mod2><Meta>c" { "copy-clipboard" () };
  bind "<Meta>v" { "paste-clipboard" () }; bind "<Mod2>v" { "paste-clipboard" () }; bind "<Mod2><Meta>v" { "paste-clipboard" () };
  bind "<Meta>a" { "move-cursor" (buffer-ends, -1, 0) "move-cursor" (buffer-ends, 1, 1) };
  bind "<Mod2>a" { "move-cursor" (buffer-ends, -1, 0) "move-cursor" (buffer-ends, 1, 1) };
  bind "<Mod2><Meta>a" { "move-cursor" (buffer-ends, -1, 0) "move-cursor" (buffer-ends, 1, 1) };
}
@binding-set asbru-mac-textview {
  bind "<Meta>x" { "cut-clipboard" () }; bind "<Mod2>x" { "cut-clipboard" () }; bind "<Mod2><Meta>x" { "cut-clipboard" () };
  bind "<Meta>c" { "copy-clipboard" () }; bind "<Mod2>c" { "copy-clipboard" () }; bind "<Mod2><Meta>c" { "copy-clipboard" () };
  bind "<Meta>v" { "paste-clipboard" () }; bind "<Mod2>v" { "paste-clipboard" () }; bind "<Mod2><Meta>v" { "paste-clipboard" () };
  bind "<Meta>a" { "select-all" (1) }; bind "<Mod2>a" { "select-all" (1) }; bind "<Mod2><Meta>a" { "select-all" (1) };
}
entry { -gtk-key-bindings: asbru-mac-entry; }
textview { -gtk-key-bindings: asbru-mac-textview; }
CSS
my $MAC_KEYS_DONE = 0;
sub macGtkKeyBindings {
    return 0 unless isMac();
    return 1 if $MAC_KEYS_DONE;
    my $screen = Gtk3::Gdk::Screen::get_default() or return 0;
    my $css = Gtk3::CssProvider->new();
    $css->load_from_data($MAC_KEY_CSS);
    Gtk3::StyleContext::add_provider_for_screen($screen, $css, 600);    # GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
    $MAC_KEYS_DONE = 1;
    return 1;
}

# GTK on macOS leaves a popup menu on screen when the user switches to another
# application. While the menu is open, close it as soon as no window of ours is active.
sub macPopdownWhenInactive {
    my $menu = shift;
    return 0 unless isMac() && $menu;
    Glib::Timeout->add(250, sub {
        return 0 unless $menu->get_visible();
        return 1 if grep { $_->get_window_type() eq 'toplevel' && $_->is_active() } Gtk3::Window::list_toplevels();
        $menu->popdown();
        return 0;
    });
    return 1;
}

sub macGtkVncAvailable {
    if (!isMac()) {
        return 0;
    }
    if (!defined $GTKVNC) {
        $GTKVNC = eval {
            require Glib::Object::Introspection;
            Glib::Object::Introspection->setup(basename => 'GtkVnc', version => '2.0', package => 'GtkVnc');
            1;
        } ? 1 : 0;
        if (!$GTKVNC) {
            print STDERR "INFO: gtk-vnc not available, VNC sessions open in an external viewer ($@)\n";
        }
    }
    return $GTKVNC;
}

1;
