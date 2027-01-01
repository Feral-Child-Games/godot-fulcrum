shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// The same for a moving part.
#define MOVES
#include "ghost.gdshaderinc"
