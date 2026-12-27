package Wnck;

use Glib::Object::Introspection;

sub import {
  # libwnck is X11-only: not available on macOS
  return if $^O eq 'darwin';
  Glib::Object::Introspection->setup(basename => 'Wnck',
                                     version => '3.0',
                                     package => 'Wnck');
}

1;
