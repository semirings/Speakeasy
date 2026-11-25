/// Friendly names for Blender's own identifiers.
///
/// A script may write `set the start handle type of bone "Hose" ...` instead of
/// `bbone_handle_type_start`, and `run operator add grease pencil` instead of
/// `object.grease_pencil_add`. The exact Blender names always work too.
///
/// A phrase is lower case words separated by single spaces. Unknown phrases are
/// not an error here: a property phrase falls back to its words joined with
/// `_` (`display type` -> `display_type`), so a synonym is only needed where
/// the friendly words differ from Blender's.
///
/// Every target here was checked against Blender 5.2.3.
library;

/// Property phrase -> Blender property name.
const Map<String, String> blenderPropertySynonyms = <String, String>{
  // bendy bones
  'bendy segments': 'bbone_segments',
  'bendy ease in': 'bbone_easein',
  'bendy ease out': 'bbone_easeout',
  'start handle type': 'bbone_handle_type_start',
  'end handle type': 'bbone_handle_type_end',
  'start handle': 'bbone_custom_handle_start',
  'end handle': 'bbone_custom_handle_end',
  // bones
  'deform': 'use_deform',
  'inherit rotation': 'use_inherit_rotation',
  // grease pencil drawing
  'stroke placement': 'gpencil_stroke_placement_view3d',
  'surface offset': 'gpencil_surface_offset',
};

/// Operator phrase -> Blender operator id.
const Map<String, String> blenderOperatorSynonyms = <String, String>{
  // adding things
  'add grease pencil': 'object.grease_pencil_add',
  'add grease pencil layer': 'grease_pencil.layer_add',
  'add armature': 'object.armature_add',
  'add bone': 'armature.bone_primitive_add',
  'add modifier': 'object.modifier_add',
  'add bone constraint': 'pose.constraint_add',
  'add object constraint': 'object.constraint_add',
  'duplicate': 'object.duplicate',
  // grease pencil
  'project strokes': 'grease_pencil.reproject',
  // meshes
  'subdivide': 'mesh.subdivide',
  'loop cut': 'mesh.loopcut_slide',
  'fill grid': 'mesh.fill_grid',
  'delete elements': 'mesh.delete',
  'merge by distance': 'mesh.remove_doubles',
  'extrude': 'mesh.extrude_region_move',
  // objects
  'convert': 'object.convert',
  'shade smooth': 'object.shade_smooth',
  'change mode': 'object.mode_set',
};

/// The Blender property name for the words of a property phrase.
String blenderPropertyName(List<String> words) {
  final String phrase = words.join(' ');
  return blenderPropertySynonyms[phrase] ?? words.join('_');
}
