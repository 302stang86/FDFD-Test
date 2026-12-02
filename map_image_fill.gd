extends RefCounted

const MAX_INPUT := 8 * 1024 * 1024
const MAX_BYTES := 18 * 1024
const MAX_EDGE := 256

static func from_upload(bytes: PackedByteArray, extension: String) -> String:
	if bytes.is_empty() or bytes.size() > MAX_INPUT:
		return ""
	var image := Image.new()
	var error: Error
	match extension.to_lower():
		"png": error = image.load_png_from_buffer(bytes)
		"jpg", "jpeg": error = image.load_jpg_from_buffer(bytes)
		"webp": error = image.load_webp_from_buffer(bytes)
		_: return ""
	if error != OK or image.is_empty():
		return ""
	image.convert(Image.FORMAT_RGBA8)
	var longest := maxi(image.get_width(), image.get_height())
	if longest > MAX_EDGE:
		var scale_down := float(MAX_EDGE) / longest
		image.resize(maxi(1, roundi(image.get_width() * scale_down)), maxi(1, roundi(image.get_height() * scale_down)), Image.INTERPOLATE_LANCZOS)
	var encoded := image.save_png_to_buffer()
	while encoded.size() > MAX_BYTES:
		image.resize(maxi(1, roundi(image.get_width() * 0.75)), maxi(1, roundi(image.get_height() * 0.75)), Image.INTERPOLATE_LANCZOS)
		encoded = image.save_png_to_buffer()
	return Marshalls.raw_to_base64(encoded)

static func png_bytes(encoded: Variant) -> PackedByteArray:
	if not encoded is String or encoded.length() > MAX_BYTES * 4 / 3 or encoded.length() < 32:
		return PackedByteArray()
	var bytes := Marshalls.base64_to_raw(encoded)
	if bytes.size() < 33 or bytes.size() > MAX_BYTES:
		return PackedByteArray()
	if bytes.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]) or bytes.slice(12, 16).get_string_from_ascii() != "IHDR":
		return PackedByteArray()
	# Check the PNG's dimensions before invoking the decoder on a shared map.
	for offset in [16, 20]:
		var dimension: int = bytes[offset] << 24 | bytes[offset + 1] << 16 | bytes[offset + 2] << 8 | bytes[offset + 3]
		if dimension < 1 or dimension > MAX_EDGE:
			return PackedByteArray()
	return bytes

static func texture(encoded: Variant) -> ImageTexture:
	var bytes := png_bytes(encoded)
	if bytes.is_empty():
		return null
	var image := Image.new()
	if image.load_png_from_buffer(bytes) != OK:
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

static func bounds(points: PackedVector2Array) -> Rect2:
	var rect := Rect2(points[0], Vector2.ZERO)
	for p in points:
		rect = rect.expand(p)
	return rect

static func uv(point: Vector2, rect: Rect2) -> Vector2:
	return (point - rect.position) / rect.size.max(Vector2.ONE * 0.001)
