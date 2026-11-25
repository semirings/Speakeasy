/// The commands Speakeasy ships with, gathered in one registry.
library;

import 'core/core.dart';
import 'extensions/blender.dart';

/// A registry holding every extension's commands. An application that wants
/// the whole language passes this to `Runtime(commands: ...)` and to
/// `Parser.parseScript(..., registry: ...)`.
CommandRegistry standardCommands() {
  final CommandRegistry registry = CommandRegistry();
  registerBlender(registry);
  return registry;
}
