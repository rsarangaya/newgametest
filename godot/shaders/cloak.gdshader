// The cloak's cel shading: toon_cutout.gdshader with the swing of cloak.gdshaderinc.
shader_type spatial;
render_mode cull_disabled;
#define CUTOUT
#define CLOAK
#include "res://shaders/cloak.gdshaderinc"
#include "res://shaders/toon.gdshaderinc"
