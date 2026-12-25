/// The commands Speakeasy ships with, gathered in one registry.
library;

import 'core/core.dart';
import 'extensions/blender.dart';
import 'extensions/d4m.dart';

/// A registry holding every extension's commands. An application that wants
/// the whole language passes this to `Runtime(commands: ...)` and to
/// `Parser.parseScript(..., registry: ...)`.
CommandRegistry standardCommands() {
  final CommandRegistry registry = CommandRegistry();
  registerBlender(registry);
  return registry;
}

/// The D4M vocabulary on top of the base language, without Blender. An
/// application that works on associative arrays (DoubleNaught) passes this to
/// `Runtime(commands: ...)` and `Parser.parseScript(..., registry: ...)`.
CommandRegistry d4mCommands() {
  final CommandRegistry registry = CommandRegistry();
  registerD4m(registry);
  return registry;
}
