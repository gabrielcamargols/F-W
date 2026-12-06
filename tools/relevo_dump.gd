extends Node
## Exporta o mapa 2D gerado (sem relevo) para o gerador de relevo.
## uso: godot --path . -- --exportar-mapa2d
##      python3 tools/gerar_relevo.py terreno3d/fonte/mapa_2d.json terreno3d
##      godot --path . -- --importar-relevo
const SAIDA := "res://terreno3d/fonte/mapa_2d.json"
func _ready():
	await get_tree().process_frame
	var g = Game
	g.nova_aventura(); g.explorador_id="gah"; g.definir_inicial("bullmor"); g.visitou_mapa=true
	g.biomas_liberados = ["floresta","vale","lagoa","penhascos","caldeira","canion"]
	get_tree().change_scene_to_file("res://scenes/world.tscn")
	for i in 60: await get_tree().process_frame
	var w = get_tree().current_scene
	var G = w.g
	var d := {"W":G.W,"H":G.H,"terreno":Marshalls.raw_to_base64(G.terreno),"bioma":Marshalls.raw_to_base64(G.bioma),"bv":Marshalls.raw_to_base64(G.borda_v),"bh":Marshalls.raw_to_base64(G.borda_h),"centros":{},"centro":[G.centro.x,G.centro.y],"portoes":[],"inicio":[G.inicio.x,G.inicio.y]}
	for k in G.centros: d["centros"][k]=[G.centros[k].x,G.centros[k].y]
	# mapa desenhado: porto, cais das ilhas e água desenhada (rios e lagos vêm do desenho)
	d["desenho"] = G.ilhas.size() > 0 or G.porto.x >= 0
	d["porto"] = [G.porto.x, G.porto.y]
	d["cais"] = []
	for il in G.ilhas: d["cais"].append([il["cais"].x, il["cais"].y])
	for p in G.portoes: d["portoes"].append([p["tile"].x,p["tile"].y,p.get("para","")])
	var f := FileAccess.open(ProjectSettings.globalize_path(SAIDA), FileAccess.WRITE); f.store_string(JSON.stringify(d)); f.close()
	print("dump ok ", G.W, " ", G.portoes.size())
	get_tree().quit()
