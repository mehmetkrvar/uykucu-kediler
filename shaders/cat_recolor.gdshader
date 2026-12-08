shader_type canvas_item;

// Recolours the painted tabby cat pictures (assets/art/cats/tabby, cats/special) into one coat.
// The source tabby has warm fur (hue ~20-35 deg, saturation ~0.2-0.4, luminance ~0.80), darker
// stripes (luminance ~0.47), a dark brown outline (~0.20), a cream belly / muzzle (low saturation,
// luminance ~0.96), pink ears / nose / blush and an olive-green iris.
// Fur, stripes and outline are re-mapped by luminance onto outline -> stripe -> fur -> highlight,
// the belly is tinted to belly_color, the iris to eye_color; pink stays as painted.
// Colours are plain vec3 (sRGB values straight from GDScript Color), no source_color hint, so the
// maths matches in Compatibility and Forward+/Mobile 2D.

uniform vec3 fur_color = vec3(0.906, 0.775, 0.642);
uniform vec3 stripe_color = vec3(0.575, 0.428, 0.317);
uniform vec3 belly_color = vec3(0.99, 0.95, 0.89);
uniform vec3 eye_color = vec3(0.48, 0.48, 0.36);
uniform float stripe_strength = 1.0;
// 0 = picture exactly as painted, 1 = full recolour.
uniform float recolor_amount = 1.0;
// Pixels at least this saturated and this bright keep their painted colour (the box cardboard).
uniform float keep_saturation = 2.0;
uniform float keep_value = 0.62;
// The protection above applies only below this UV y (2.0 = nowhere).
uniform float keep_uv_y = 2.0;
// UV y where the painted ground shadow starts (2.0 = no shadow handling). Below it, light and
// low-saturation pixels that are not bright paws keep their painted beige.
uniform float ground_uv_y = 2.0;
// Flat muted silhouette (locked album portraits): 0 = off, 1 = on.
uniform float silhouette = 0.0;
uniform vec4 silhouette_color = vec4(0.29, 0.23, 0.20, 0.26);

const vec3 REF_OUTLINE = vec3(0.26, 0.18, 0.12);
const float L_OUTLINE = 0.20;
const float L_STRIPE = 0.47;
const float L_FUR = 0.80;
const float L_HIGH = 0.97;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

vec3 coat_ramp(float lum, vec3 outline_c, vec3 stripe_c, vec3 fur_c, vec3 high_c) {
	vec3 c0 = outline_c * clamp(lum * (1.0 / L_OUTLINE), 0.0, 1.0);
	vec3 c1 = mix(outline_c, stripe_c, clamp((lum - L_OUTLINE) * (1.0 / (L_STRIPE - L_OUTLINE)), 0.0, 1.0));
	vec3 c2 = mix(stripe_c, fur_c, clamp((lum - L_STRIPE) * (1.0 / (L_FUR - L_STRIPE)), 0.0, 1.0));
	vec3 c3 = mix(fur_c, high_c, clamp((lum - L_FUR) * (1.0 / (L_HIGH - L_FUR)), 0.0, 1.0));
	vec3 low = mix(c0, c1, step(L_OUTLINE, lum));
	vec3 high = mix(c2, c3, step(L_FUR, lum));
	return mix(low, high, step(L_STRIPE, lum));
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	// Skip fully transparent bounding-box pixels immediately (~45% of cat sprite area).
	if (tex.a < 0.004) {
		discard;
	}
	// Uniform short-circuit for locked album silhouettes: no HSV / ramp work needed.
	if (silhouette > 0.999) {
		COLOR = vec4(silhouette_color.rgb, tex.a * silhouette_color.a) * v_modulate;
	} else {
		vec3 src = tex.rgb;

		float mx = max(src.r, max(src.g, src.b));
		float mn = min(src.r, min(src.g, src.b));
		float d = mx - mn;
		float sat = mx > 0.0001 ? d / mx : 0.0;
		float val = mx;
		float hue = 0.0;
		if (d > 0.0001) {
			float inv_d = 1.0 / d;
			if (mx == src.r) {
				hue = mod((src.g - src.b) * inv_d, 6.0);
			} else if (mx == src.g) {
				hue = (src.b - src.r) * inv_d + 2.0;
			} else {
				hue = (src.r - src.g) * inv_d + 4.0;
			}
			hue *= 60.0;
		}
		float lum = dot(src, vec3(0.299, 0.587, 0.114));

		vec3 stripe_c = mix(fur_color * 0.9, stripe_color, clamp(stripe_strength, 0.0, 1.0));
		vec3 outline_c = REF_OUTLINE * 0.45 + stripe_c * (0.42 * 0.55);
		vec3 high_c = mix(fur_color, belly_color, 0.35);

		vec3 col = coat_ramp(lum, outline_c, stripe_c, fur_color, high_c);

		// Cream belly / muzzle / paws: bright and low saturation.
		float belly_w = smoothstep(0.62, 0.72, lum - 0.9 * sat) * smoothstep(0.70, 0.80, val);
		col = mix(col, belly_color * clamp(lum * 1.0416667, 0.0, 1.05), belly_w);

		// Pink ears, nose and blush stay as painted.
		float hue_red = min(hue, 360.0 - hue);
		float pink_w = (1.0 - smoothstep(10.0, 17.0, hue_red)) * smoothstep(0.12, 0.20, sat) * smoothstep(0.62, 0.75, val);
		col = mix(col, src, pink_w);

		// Olive-green iris -> eye colour (keeps the dark pupil ring through luminance).
		float eye_w = smoothstep(40.0, 50.0, hue) * (1.0 - smoothstep(170.0, 190.0, hue)) * smoothstep(0.05, 0.12, sat);
		col = mix(col, eye_color * clamp(lum * 2.0, 0.0, 1.35), eye_w);

		// Protected saturated colours (cardboard box — uniform branch, zero divergence).
		if (keep_uv_y < 1.5 && UV.y >= keep_uv_y) {
			float keep_w = smoothstep(keep_saturation, keep_saturation + 0.05, sat) * smoothstep(keep_value - 0.05, keep_value, val);
			keep_w = max(keep_w, smoothstep(0.62, 0.72, sat) * (1.0 - smoothstep(0.38, 0.48, val)));
			col = mix(col, src, keep_w);
		}

		// Painted ground shadow under the paws stays beige for every coat.
		if (ground_uv_y < 1.5 && UV.y >= ground_uv_y) {
			float ground_w = smoothstep(ground_uv_y, ground_uv_y + 0.03, UV.y)
				* smoothstep(0.40, 0.50, val)
				* (1.0 - smoothstep(0.24, 0.32, sat))
				* (1.0 - smoothstep(0.91, 0.95, val));
			col = mix(col, src, ground_w);
		}

		col = mix(src, clamp(col, 0.0, 1.0), clamp(recolor_amount, 0.0, 1.0));

		vec4 out_c = vec4(col, tex.a);
		if (silhouette > 0.001) {
			out_c = mix(out_c, vec4(silhouette_color.rgb, tex.a * silhouette_color.a), clamp(silhouette, 0.0, 1.0));
		}
		COLOR = out_c * v_modulate;
	}
}
