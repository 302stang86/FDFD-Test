extends RefCounted

const SIZE := 128
const OPTIONS := {
	"fill": ["dirt", "asphalt", "gravel"],
	"floor": ["concrete", "wood", "checker", "blue_concrete", "terrazzo", "marble", "stone_tile", "carpet", "dark_parquet", "cream_tile"],
	"roof": ["tar", "steel", "blue_metal", "aged_concrete", "rust_metal"],
}
const PRESETS := {
	"marble": ["Weathered marble", "#797872", "#d0c9bb", 2.0],
	"stone_tile": ["Rough stone tile", "#494b47", "#9e9a89", 2.0],
	"carpet": ["Worn charcoal carpet", "#353b3e", "#71716b", 1.5],
	"dark_parquet": ["Dark parquet", "#392b23", "#8d735d", 2.4],
	"cream_tile": ["Cream ceramic tile", "#9b8c77", "#d9d2c2", 1.6],
	"aged_concrete": ["Weathered concrete roof", "#5f605b", "#a7a294", 2.5],
	"rust_metal": ["Rust-stained metal", "#55443a", "#a58b70", 2.4],
	"dirt": ["Packed dirt", "#76604b", "#a28c6f", 2.0],
	"asphalt": ["Cracked asphalt", "#44494d", "#73787b", 2.4],
	"gravel": ["Mixed gravel", "#575350", "#a2a09a", 1.7],
	"concrete": ["Sealed concrete", "#92918a", "#c2beb1", 3.0],
	"wood": ["Worn wood planks", "#675440", "#a38d71", 2.4],
	"checker": ["Checker tile", "#545559", "#c7c5b4", 1.4],
	"blue_concrete": ["Blue-gray concrete", "#577183", "#93aab5", 3.0],
	"terrazzo": ["Sage terrazzo", "#688079", "#b2c9ae", 1.4],
	"tar": ["Weathered tar", "#3e4247", "#676f75", 2.5],
	"steel": ["Corrugated steel", "#5d6669", "#a7aead", 1.8],
	"blue_metal": ["Blue standing-seam metal", "#355873", "#789bad", 2.4],
}

static var textures: Dictionary = {}
static var swatches: Dictionary = {}

static func valid(kind: Variant, id: Variant) -> bool:
	return kind is String and id is String and OPTIONS.get(kind, []).has(id)

static func icon(id: String) -> ImageTexture:
	if not swatches.has(id):
		var sample := texture(id).get_image()
		sample.resize(36, 36, Image.INTERPOLATE_LANCZOS)
		swatches[id] = ImageTexture.create_from_image(sample)
	return swatches[id]

static func texture(id: String) -> ImageTexture:
	if textures.has(id):
		return textures[id]
	var spec: Array = PRESETS[id]
	var dark := Color(spec[1])
	var light := Color(spec[2])
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.frequency = 1.0
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	var grain := RandomNumberGenerator.new()
	grain.seed = absi(id.hash())
	for y in SIZE:
		for x in SIZE:
			var uv := Vector2(x, y) / SIZE
			var broad := periodic_noise(noise, uv, Vector2(8, 8))
			var detail := periodic_noise(noise, uv, Vector2(24, 24))
			var speck := grain.randf_range(-0.16, 0.16)
			var value := 0.5 + broad * 0.35 + detail * 0.22 + speck
			match id:
				"asphalt":
					var crack := absf(sin(TAU * (uv.x * 2.0 + uv.y + broad * 0.32)))
					value -= 0.55 * (1.0 - smoothstep(0.018, 0.12, crack))
				"gravel", "terrazzo":
					value += 0.38 if detail > 0.16 else -0.15
				"concrete", "blue_concrete", "stone_tile", "cream_tile", "aged_concrete":
					if minf(fposmod(uv.x, 0.5), fposmod(uv.y, 0.5)) < 0.014:
						value *= 0.32
				"wood", "dark_parquet":
					var board := floori(uv.y * 8.0)
					value += 0.5 * periodic_noise(noise, uv, Vector2(3, 76)) + (board % 3 - 1) * 0.11
					if fposmod(uv.y, 0.125) < 0.014:
						value *= 0.19
				"checker":
					value = 0.16 + detail * 0.15 + speck if (floori(uv.x * 4.0) + floori(uv.y * 4.0)) % 2 == 0 else 0.82 + detail * 0.15 + speck
				"marble":
					value += 0.35 * sin(TAU*(uv.x*2.0+uv.y*3.0+ broad*.55))
				"carpet":
					value += speck * 0.6 + .12*sin(TAU*uv.x*32.0)*sin(TAU*uv.y*32.0)
				"rust_metal":
					value += .28*sin(TAU*uv.x*8.0)+broad*.4
				"tar":
					if fposmod(uv.y, 0.25) < 0.016:
						value *= 0.28
				"steel":
					value = 0.50 + 0.37 * sin(TAU * uv.x * 12.0) + broad * 0.15 + speck * 0.4
				"blue_metal":
					var seam := fposmod(uv.x, 0.25)
					value += 0.36 if seam < 0.019 else (-0.31 if seam < 0.043 else 0.0)
			image.set_pixel(x, y, dark.lerp(light, clampf(value, 0.0, 1.0)))
	image.generate_mipmaps()
	var result := ImageTexture.create_from_image(image)
	textures[id] = result
	return result

static func periodic_noise(noise: FastNoiseLite, uv: Vector2, scale: Vector2) -> float:
	var p := uv * scale
	var blend := uv * uv * (Vector2(3, 3) - 2.0 * uv)
	var top := lerpf(noise.get_noise_2dv(p), noise.get_noise_2dv(p - Vector2(scale.x, 0)), blend.x)
	var bottom := lerpf(noise.get_noise_2dv(p - Vector2(0, scale.y)), noise.get_noise_2dv(p - scale), blend.x)
	return lerpf(top, bottom, blend.y)
