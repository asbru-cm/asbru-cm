package Gtk3::Gdk;

use Glib::Object::Introspection;

sub import {
  # GdkX11 does not exist on the native Quartz backend of macOS
  return if $^O eq 'darwin';
  Glib::Object::Introspection->setup(basename => 'GdkX11',
                                     version => '3.0',
                                     package => 'Gtk3::Gdk');
}

1;
