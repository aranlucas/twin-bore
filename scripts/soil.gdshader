shader_type spatial;
uniform sampler2D earth : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D packed_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tracks : filter_linear;
uniform vec4 bore;
varying vec3 pos;
varying vec3 slope;

void vertex(){
	// Follow the cutter continuously between half-metre mesh updates.
	float radial = 1.0 - smoothstep(2.1,2.9,length(VERTEX.xz - bore.xz));
	float gap = bore.y - VERTEX.y;
	float lift = clamp(gap,0.0,0.6)*(1.0-smoothstep(0.62,1.0,gap));
	VERTEX.y += lift*radial*bore.w;
	pos = VERTEX;
	slope = NORMAL;
}

void fragment(){
	vec3 w = pow(abs(slope),vec3(4.0));
	w /= max(dot(w,vec3(1.0)),0.001);
	vec3 p = pos / 4.2;
	vec3 base = texture(earth,p.xz).rgb*w.y + texture(earth,p.zy).rgb*w.x + texture(earth,p.xy).rgb*w.z;
	vec3 macro = texture(earth,mat2(vec2(0.24,0.19),vec2(-0.19,0.24))*p.xz).rgb;
	vec3 arm = texture(packed_map,p.xz).rgb;
	vec3 bump = texture(relief,p.xz).xyz*2.0-1.0;
	vec3 side = texture(relief,p.zy).xyz*2.0-1.0;
	vec3 back = texture(relief,p.xy).xyz*2.0-1.0;
	vec3 detail = vec3(bump.x,0.0,bump.y)*w.y + vec3(0.,side.y,side.x)*w.x + vec3(back.xy,0.)*w.z;
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX)*detail*0.68);
	float layer = 0.94+0.06*sin(3.0*pos.y+macro.r*6.0);
	ALBEDO = base * vec3(1.19,1.01,0.86) * (macro.r+0.64) * layer * mix(0.64,1.0,smoothstep(-6.,0.,pos.y));
	// Folded beds run continuously through the shaft and tunnel walls.
	float depth = -pos.y + 0.54*sin(pos.x*0.46 + pos.z*0.21) + 0.85*(base.r-0.3);
	float bed = depth + 0.18*sin(pos.z*1.8 + pos.x*0.4) + 0.35*macro.r;
	vec3 rock = mix(vec3(1.0),vec3(1.36,0.69,0.45),smoothstep(3.8,4.2,depth));
	rock = mix(rock,vec3(0.42,0.83,1.44),smoothstep(7.4,7.8,depth));
	rock = mix(rock,vec3(0.73,0.54,1.33),smoothstep(16.5,17.0,depth));
	rock = mix(rock,vec3(0.43,0.43,0.51),smoothstep(23.0,23.4,depth));
	float seam = 1.0-smoothstep(0.02,0.16,abs(sin(bed*1.95)));
	float deep = smoothstep(4.,8.,depth);
	ALBEDO *= rock*(1.0+deep*(0.19*sin(9.0*bed)+0.38*seam));
	EMISSION = deep*seam*mix(vec3(0.012,0.055,0.072),vec3(0.13,0.042,0.016),smoothstep(20.,24.,depth));
	float tread = texture(tracks,pos.xz/48.+0.5).r * smoothstep(-0.18,0.0,pos.y);
	ALBEDO *= 1.0-tread*0.38;
	ROUGHNESS = max(arm.g,0.58);
	AO = arm.r;
}
