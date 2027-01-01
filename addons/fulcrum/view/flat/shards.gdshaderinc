// Cuts one piece out of a hull drawn from sprites. shard_inside() returns the distance from the
// torn edge, below 0 if the point belongs to another piece.

instance uniform vec4 shard = vec4(0.0, 5.0, 0.0, 20.0);    // number of the piece, number of pieces, time it broke, width of the hull
instance uniform vec4 hearts0 = vec4(1e6);
instance uniform vec4 hearts1 = vec4(1e6);
instance uniform vec4 hearts2 = vec4(1e6);
instance uniform vec4 hearts3 = vec4(1e6);
instance uniform vec4 hearts4 = vec4(1e6);

float shard_inside(vec2 p) {
	vec2 hearts[10] = {hearts0.xy, hearts0.zw, hearts1.xy, hearts1.zw, hearts2.xy, hearts2.zw,
			hearts3.xy, hearts3.zw, hearts4.xy, hearts4.zw};
	int me = int(shard.x + 0.5);
	float mine = distance(p, hearts[me]);
	float other = 1e9;
	for (int i = 0; i < int(shard.y + 0.5); i++) {
		if (i != me) {
			other = min(other, distance(p, hearts[i]));
		}
	}
	return other - mine;
}
