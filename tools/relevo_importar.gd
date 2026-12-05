extends Node
## Importa o relevo gerado por tools/gerar_relevo.py para o Terrain3D:
##   godot --path . -- --importar-relevo
## Lê terreno3d/fonte/*.f32|*.u8, cria as texturas (assets), grava os dados do Terrain3D em
## res://terreno3d/dados e o conjunto de texturas em res://terreno3d/assets.res.
## Depois de esculpir/pintar o terreno no editor do Godot, rode -- --sincronizar-relevo para
## atualizar as alturas por bloco que a lógica do jogo usa (andável, água, colisão).

const N := 512
const DIR := "res://terreno3d/"
const BIOMAS := ["floresta", "vale", "lagoa", "penhascos", "caldeira", "canion"]


func _ready() -> void:
	await get_tree().process_frame
	var t3d: Node3D = ClassDB.instantiate("Terrain3D")
	add_child(t3d)
	t3d.vertex_spacing = 0.5
	t3d.assets = criar_assets()
	var alt := Image.create_from_data(N, N, false, Image.FORMAT_RF, FileAccess.get_file_as_bytes(DIR + "fonte/altura_512.f32"))
	var tx := FileAccess.get_file_as_bytes(DIR + "fonte/textura_512.u8")
	var cr := FileAccess.get_file_as_bytes(DIR + "fonte/cor_512.u8")
	var ctl := Image.create(N, N, false, Image.FORMAT_RF)
	var cor := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var i := (y * N + x) * 3
			var v: int = Terrain3DUtil.enc_base(tx[i]) | Terrain3DUtil.enc_overlay(tx[i + 1]) | Terrain3DUtil.enc_blend(tx[i + 2])
			ctl.set_pixel(x, y, Color(Terrain3DUtil.as_float(v), 0, 0, 1))
			cor.set_pixel(x, y, Color8(cr[i], cr[i + 1], cr[i + 2], 255))
	t3d.data.import_images([alt, ctl, cor], Vector3.ZERO, 0.0, 1.0)
	DirAccess.make_dir_recursive_absolute(DIR + "dados")
	for f in DirAccess.get_files_at(DIR + "dados"):
		DirAccess.remove_absolute(DIR + "dados/" + f)
	t3d.data.save_directory(DIR + "dados")
	ResourceSaver.save(t3d.assets, DIR + "assets.res")
	print("RELEVO importado: regiões ", t3d.data.get_region_count(), " altura(128,128)=", t3d.data.get_height(Vector3(128, 0, 128)))
	get_tree().quit()


static func criar_assets() -> Resource:
	var assets: Resource = ClassDB.instantiate("Terrain3DAssets")
	var lista: Array = []
	for i in BIOMAS.size():
		for row in 5:
			var ta: Resource = ClassDB.instantiate("Terrain3DTextureAsset")
			ta.name = "%s_%d" % [BIOMAS[i], row]
			ta.id = i * 5 + row
			ta.albedo_texture = load(DIR + "texturas/%s_%d.png" % [BIOMAS[i], row])
			ta.uv_scale = 0.25
			ta.normal_texture = load(DIR + "texturas/normal_plano.png")
			ta.normal_depth = 0.0
			ta.roughness = 0.0
			# chão e capim: gira/desloca um pouco cada repetição para não aparecer a grade da textura
			ta.detiling_rotation = 0.22 if row in [0, 2, 3] else 0.0
			if "detiling_shift" in ta:
				ta.detiling_shift = 0.35 if row in [0, 2, 3] else 0.0
			lista.append(ta)
	assets.texture_list = lista
	return assets
