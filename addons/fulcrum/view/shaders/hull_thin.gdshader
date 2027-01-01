shader_type spatial;

// A hull with some of its pixels left out: during a cloak, in a gate, or while it changes to its
// simple version. It is used only for that time; see FcHullShop.thin().
#define THIN
#include "hull_body.gdshaderinc"
