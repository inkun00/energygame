shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;

// 0 reservoir cutaway, 1 penstock cutaway, 2 free jet, 3 tailrace, 4 outfall
uniform int region = 0;
uniform float clock_s = 0.0;
uniform float phase = 0.0;
uniform float flux : hint_range(0.0, 1.0) = 0.0;
uniform float opening : hint_range(0.0, 1.0) = 0.0;
uniform float depth = 0.0;
uniform float activity = 1.0;
uniform float reach = 1.0;
uniform float drain = 0.0;
uniform float intake_y = 0.5;

float hash21(vec2 p) {
	vec3 p3 = fract(p.xyx * vec3(0.1031,0.1030,0.0973));
	p3 += dot(p3,p3.yzx + 33.33);
	return fract((p3.x+p3.y)*p3.z);
}
float noise(vec2 p) {
	vec2 f = fract(p);
	vec2 i = floor(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
	           mix(hash21(i+vec2(0,1)),hash21(i+vec2(1)),f.x),f.y);
}

void vertex() {
	if (region == 0 || region == 3) {
		float amp = region == 0 ? 0.047 / max(0.5,depth) : 0.012 + 0.053 * flux * (1.0-UV.x);
		float x = VERTEX.x;
		float wave = sin(x*4.2-clock_s*2.2)+0.5*sin(x*8.9+clock_s*2.9)+0.26*sin(17.0*x-clock_s*4.6);
		VERTEX.y += amp * wave * pow(1.0-UV.y,4.0) * activity;
	} else if (region == 2 || region == 4) {
		// The free sheet bends down after it leaves the metal guide.
		VERTEX.y += (region==2 ? 0.032 : 0.148) * UV.x*(1.0-UV.x)*4.0;
		VERTEX.y += 0.015 * UV.x * activity * sin(22.0*UV.x - 13.0*phase);
	}
}

void fragment() {
	vec2 uv = UV;
	float t = clock_s;
	vec3 c;
	float alpha = 1.0;
	if (region == 0) {
		// Depth tint, moving caustics and eddies drawn into the active inlet.
		vec2 p = vec2(uv.x*13.0,uv.y*max(0.4,depth)*1.6);
		float vortex = exp(-3.2*length(vec2((1.0-uv.x)*4.0,(uv.y-intake_y)*2.0))) * flux;
		p.y += sin(p.x*2.0-t*2.1)*0.073;
		p.x -= 0.16*t;
		float a = noise(p*vec2(0.82,2.5));
		float b = noise(p*vec2(1.1,3.4)+a+vec2(0.34*t,0.11*t));
		c = mix(vec3(0.16,0.75,0.84),vec3(0.018,0.25,0.50),pow(uv.y,0.74));
		c += 0.082*(a+b-0.84)+0.063*pow(1.0-abs(a-b),10.0)*(1.0-uv.y);
		float y = uv.y * max(depth,0.1);
		float shimmer = noise(vec2(uv.x*27.0-t*1.6,y*27.0+t*0.19));
		float lip = 1.0-smoothstep(0.03,0.057+0.06*shimmer,y);
		float ripple = smoothstep(0.64,0.8,shimmer)*exp(-2.5*y);
		c = mix(c,vec3(0.82,1.0,0.99),lip*0.82+ripple*0.9);
		// Broken sky reflections stay near the surface as the water level changes.
		float sky = exp(-1.6*y) * smoothstep(0.45,0.76,b + 0.12*shimmer);
		c = mix(c,vec3(0.74,0.96,1.0),sky * 0.54);
		c += vortex * smoothstep(0.34,0.84,noise(vec2((uv.x*10.0-t*1.8),uv.y*depth*24.0)));
	} else if (region == 3) {
		float f = flux * exp(-abs(uv.x-0.325)*5.0);
		vec2 p = vec2(uv.x*14.0-phase*2.8,uv.y*8.3);
		float a = noise(p);
		float b = noise(p*1.68+vec2(t*0.4,a*2.0));
		float eye = length(vec2((uv.x-0.325)*4.3,uv.y*1.38));
		float rings = 0.5+0.5*sin(eye*23.0-t*9.0+b*3.0);
		float foam = smoothstep(0.35,0.74,b*0.47+a*0.35+rings*0.24);
		c = mix(vec3(0.03,0.38,0.61),vec3(0.06,0.79,0.85),a*0.53+0.34*(1.0-uv.y));
		c += 0.5*(1.0-smoothstep(0.02,0.13+a*0.07,uv.y));
		c = mix(c,vec3(0.88,1.0,1.0),min(1.0,foam*(0.10+f*2.9)));
	} else {
		float x = uv.x;
		float y = uv.y*2.0-1.0;
		float length_scale = region==1 ? 12.0 : 3.8;
		float turb = region==1 ? 0.13 : 0.19+x*0.61;
		float warp = noise(vec2(x*length_scale-phase*1.4, y*2.4+t*0.72))-0.5;
		float cross_flow = y + warp * turb;
		float side = abs(cross_flow);
		float streak = noise(vec2(x*length_scale-phase*2.0, cross_flow*7.4));
		float fine = noise(vec2(x*length_scale*2.2-phase*4.55, cross_flow*14.0+warp));
		float rim = smoothstep(0.43,0.85,side+streak*0.22);
		float foam = smoothstep(0.56,0.89,0.52*streak+0.38*fine+rim*0.16+0.18*turb);
		c = mix(vec3(0.01,0.32,0.63),vec3(0.11,0.88,0.91),0.44+0.37*streak-y*0.18);
		c += vec3(0.15,0.16,0.16)*fine;
		c = mix(c,vec3(0.94,1.0,1.0),min(1.0,foam+0.23*rim));
		if (region == 1) {
			float pressure = smoothstep(0.0,0.20,opening);
			c = mix(vec3(0.054,0.28,0.43)+vec3(0.04,0.14,0.17)*(1.0-side),c,pressure);
			c += 0.22*(1.0-smoothstep(0.0,0.14,abs(y+0.65)));
			alpha = 1.0-smoothstep(0.86,1.0,abs(y));
		} else {
			float width = (0.26+0.67*sqrt(flux))*(1.0-0.14*x);
			alpha = (1.0-smoothstep(width-0.12,width+0.07,side));
			alpha *= (1.0-smoothstep(reach-0.06,reach+0.04,x)) * smoothstep(drain-0.04,drain+0.03,x);
		}
	}
	ALBEDO = c;
	ALPHA = alpha;
}
