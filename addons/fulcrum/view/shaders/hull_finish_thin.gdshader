shader_type spatial;

// A hull with a finish, while some of its pixels are left out.
#define THIN
#define FINISH
#include "hull_body.gdshaderinc"
