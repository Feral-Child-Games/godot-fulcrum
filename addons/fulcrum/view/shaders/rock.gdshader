shader_type spatial;
// An asteroid of the simulation, or a piece of one.

#include "rock.gdshaderinc"

void vertex() {
	local = VERTEX;
	below = 0.0;
}
