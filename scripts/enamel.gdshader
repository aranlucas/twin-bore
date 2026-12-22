shader_type spatial;
uniform vec4 paint : source_color;
uniform sampler2D dirt : repeat_enable, filter_linear_mipmap;
uniform float metal;
varying vec3 local;
varying vec3 axis;

void vertex(){
	local = VERTEX;
	axis = abs(NORMAL);
}
void fragment(){
	vec3 w = normalize(axis);
	w *= w;
	float grit = dot(w, vec3(texture(dirt,local.zy*0.66).r,
		texture(dirt,local.xz*0.66).r,texture(dirt,local.xy*0.66).r));
	float dust = smoothstep(0.25,0.63,grit)*(1.0-smoothstep(0.1,1.85,local.y));
	float exposed = smoothstep(0.58,0.76,grit);
	vec3 color = mix(paint.rgb * (0.74+grit*0.5),vec3(0.21,0.19,0.16),exposed);
	ALBEDO = mix(color,vec3(0.21,0.14,0.085),dust*0.61);
	METALLIC = mix(metal,0.78,exposed);
	ROUGHNESS = 0.23+0.48*grit+0.15*dust;
}
