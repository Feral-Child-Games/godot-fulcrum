shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never;

// Clear panes in a hull. They show what is behind them and cast no shadow. They are transparent
// already, so they can also be cloaked and cut by a gate without another shader.
#define PANE
#define THIN
#include "hull_body.gdshaderinc"
