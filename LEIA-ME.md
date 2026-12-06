# Faun World — Primeira Expedição (demo Godot 4.7)

## Como rodar
1. Abra o **Godot 4.7** (testado no 4.7.1), clique em **Importar** e escolha `project.godot` nesta pasta.
2. Na primeira abertura, o editor importa as artes (alguns segundos).
3. Aperte **F5** (Executar projeto). A demo começa no menu principal, em **Nova aventura**.

## Android
- O APK de teste (`FaunWorld_PrimeiraExpedicao.apk`) é assinado com uma chave de depuração. Para instalar, permita "instalar apps desconhecidos" no app que abrir o arquivo (Arquivos, Chrome ou Drive).
- Para gerar de novo pelo editor, use **Projeto → Exportar → Android**. O preset já está em `export_presets.cfg` (sem Gradle, arm64 + armv7, tela em paisagem e modo imersivo). O editor precisa dos templates do 4.7.1, do SDK Android e de uma keystore de depuração configurados em Editor → Configurações → Exportar → Android.
- No celular:
  - O **joystick** à esquerda move o explorador.
  - O **botão à direita** mostra e executa a interação disponível.
  - Os botões **Faunpedia** e **Menu** ficam no alto.
  - Um toque avança as falas.
  - Na batalha, o **1º toque** numa carta mostra o efeito e o **2º** usa a habilidade.
  - O botão "voltar" do Android funciona como Esc.
- No desktop, `-- --toque` liga os controles de toque para testar.

## Controles
| Ação | Tecla |
|---|---|
| Mover | Setas ou WASD |
| Interagir / avançar fala | E |
| Confirmar | Enter |
| Voltar / menu de pausa | Esc |
| Faunpedia | F (ou Tab) |
| Histórico da batalha | H |
| Menus e cartas | Mouse (passar o mouse foca; clique usa ou foca) |

Na mesa dos iniciais e no mapa, **clicar só foca** a opção. A escolha exige **Enter** ou o botão **Escolher / Partir**, seguido de confirmação.

## Fluxo jogável
Nova aventura (Gah, Jux ou Luke) → laboratório (licença, mesa dos seis, Faunpedia, mapa) → trilha do bioma (entrada, pista opcional, Faun selvagem) → batalha com tutorial de bônus → vitória e convite (ou derrota e **Tentar de novo**) → carta revelada → aparição do Bot Peralum → tela final com licença, região e os dois Fauns.

## Exploração livre (Cânion Ancestral)
- O **Cânion Ancestral** é um mapa 2D visto de cima, com câmera que segue o explorador. Os outros cinco biomas continuam com a trilha curta.
- **Andar no capim seco** pode gerar um encontro aleatório com um Faun do bioma (Monolisco, Taturocha, Soru ou Buterock). A chance por passo e os passos de "graça" depois de voltar de uma batalha ficam em `data/biomas.json` → `canion.mapa`.
- Na batalha do mapa, **Fugir** (ação do explorador) devolve você ao mesmo ponto. Uma **derrota** leva de volta à entrada do cânion, com o parceiro recuperado.
- Depois da primeira captura e da tela final, **Continuar explorando** volta ao mapa. Novas espécies entram na equipe; uma espécie repetida se despede e volta ao capim.
- **Editar o mapa:** abra `data/mapas/canion.txt` num editor de texto. A legenda é `#` paredão, `.` chão, `,` trilha, `"` capim seco, `o` pedra, `*` cristal, `S` placa, `!` pista e `P` início. O jogo monta tudo a partir desse arquivo.
- **Arte proposta:** os blocos e objetos foram gerados por `tools/gerar_tiles_canion.py`, na paleta da carta do bioma. Para trocar, substitua `assets/mapa/canion_atlas.png` (blocos de 64 px em 4 colunas: chão, trilha, chão do capim, topo do paredão e face do paredão) e os PNGs de capim, cristal, pedra e placa. No mapa, o explorador usa a pose única da ilustração; um sprite de 4 direções seria o próximo passo.

## Kit de arte de Gah (versão 0.4)
- `assets/exploradores/*_folha.png`: folhas 4×4 de 128 px (linhas frente, costas, esquerda, direita; coluna 1 parado, caminhada 2-3-4-3). São usadas no laboratório, nas trilhas e no mapa. Na captura, o explorador aparece com a arte grande.
- `assets/mapa/canion_grade.png`: 5 linhas × 4 variações (areia, trilha, chão do capim, topo de arenito, face de blocos). O jogo escurece o topo dos platôs numa camada própria (`PLATO_TOM` em `scripts/scenes/explore.gd`) para separá-lo do chão; o arquivo original não é alterado.
- Os muros ganham dois blocos de altura onde o platô é fundo. Árvores e arbustos decoram os platôs automaticamente. No .txt do mapa, `b` coloca um arbusto e `T` uma árvore.
- Fundos de batalha: `assets/biomas/batalha_canion.jpg` e `batalha_vale.jpg`. Os outros biomas usam a paisagem da trilha até ganharem o seu.
- Logo, verso oficial e mapa-múndi sem etiquetas: `assets/logo.png`, `assets/cartas/verso.png` e `assets/mapa_mundi.jpg`. As etiquetas do mapa são desenhadas pelo jogo (posições em `ETIQUETAS`, em `scripts/ui/map_select.gd`).

## Visual (versão 0.3)
- A interface segue os mockups de Gah: painéis azul-noite, abas de título inclinadas, botões dourados com a seta ▶, Faunpedia em grade, mapa-múndi clicável e a batalha com painéis inclinados, barra de Vida larga e comandos em faixa.
- **Recortes dos mockups (provisórios):** `assets/logo.png` (logo), o mapa das regiões (substituído na 0.4) e os ícones de Vida/Ataque/Defesa em `assets/elementos/stat_*.png`, tirados das cartas.
- **Desenhado por código (provisório):** `assets/cartas/verso.png` (verso da carta) e os blocos do Cânion.
- Para trocar qualquer um, basta substituir o arquivo com o mesmo nome e tamanho parecido.
- Fundo de batalha próprio: em `data/biomas.json`, adicione `"fundo_batalha": "res://assets/biomas/<arquivo>"` ao bioma. Sem ele, a batalha usa a paisagem da trilha.

## Onde ajustar
- `data/config.json`: ações por turno, carga por habilidade, **chance de Nimbaru no Vale** (`nimbaru_chance_vale`), `forcar_selvagem` (por exemplo `"monolisco"`, para testar um encontro), velocidade do texto e a chave dos efeitos das cartas de explorador (desligados).
- `data/fauns.json`: fichas, habilidades, especiais e a "leitura" de cada efeito. Os passos de efeito estão documentados no topo de `scripts/battle/battle_engine.gd`.
- `data/biomas.json`: bônus por papel (Aliado, Selvagem, Bot e Boss), pista, reações, lista de selvagens e o **polígono caminhável** de cada trilha (em pixels 1280×720).
- `data/exploradores.json`: perfis da prancha (somente referência nesta versão).

## Estrutura
- `scenes/`: menu, escolha do explorador, laboratório, trilha, batalha e final.
- `scripts/battle/`: regras (`battle_engine.gd`) e o estado de cada Faun (`fighter.gd`), sem dependência de interface.
- `scripts/ui/`: falas, confirmação, licença, mesa dos iniciais, mapa e Faunpedia.
- `scripts/world/`: personagem andante e base das cenas exploráveis (área caminhável, colisões e o parceiro que segue o explorador).
- `assets/`: artes preparadas a partir do pacote. Os recortes têm fundo transparente; `tools/prep_assets.py` refaz tudo a partir do ZIP original.
- `tests/`: simulação de balanceamento e robô de teste (veja abaixo).

## Testes incluídos
- `godot --headless --script res://tests/sim_batalhas.gd`: simula 400 batalhas para cada combinação de inicial, bioma e selvagem local, e sinaliza combinações travadas ou com menos de 55% de vitórias.
- `godot --headless --script res://tests/test_especiais.gd`: confere o efeito de cada especial, a carga insuficiente e o fim imediato da batalha.
- `godot --path . -- --autoteste explorador=jux inicial=cotilim bioma=canion selvagem=monolisco cenario=vitoria shots=C:/temp/fotos`: joga a demo inteira pelo teclado e salva capturas de tela. Os cenários são `vitoria`, `derrota` e `carga`.
- `-- --debug-area`: mostra em verde a área caminhável e em vermelho as colisões.

## Decisões provisórias (para Gah revisar)
1. **Habilidades dos iniciais** (as fichas oficiais não vieram). Cada inicial tem um ataque básico, uma opção de dano confiável e uma de preparo ou defesa, além do especial da carta:
   - Piglek: Chifrada Faiscante · **Faísca Perfurante** (ignora a Defesa) · Carregar Estática (+1 carga, +2 Atq no próximo ataque)
   - Forjagro: Soco Vapor · **Jato de Pressão** (2 de dano direto) · Postura de Guarda (+3 Def)
   - Ponchetos: Rajada · **Redemoinho** (−2 Def no alvo até −6, mais 1 de dano direto) · Vento de Cauda (+3 Atq)
   - Cotilim: Folha Navalha · **Raiz Perfurante** (2 de dano direto: é a saída contra a Defesa alta do Cânion) · Enraizar (+2 Def, +1 carga)
   - Bullmor: Investida · **Chifre Quebra-Pedra** (−3 Def até −6, mais 1 de dano direto) · Firmar Cascos (+3 Def)
   - Hanabum: Estouro · **Faísca de Pólvora** (2 de dano direto) · Cortina de Fumaça (+3 Def, +1 carga)
2. **Leituras mais fortes dos especiais**, registradas em `fauns.json`:
   - Investida Voltaica e Cabeçada Pontiaguda (Bullmor) somam +1 ao dano mesmo quando a rolagem daria 0.
   - Absorver para Crescer aumenta Vida máxima e atual (até 4 vezes).
   - Guarda Punch causa 1 de dano direto por marcador e exige ao menos 1 marcador.
   - Nuvem de Pólvora e Em Segurança evitam a próxima ação ofensiva.
   - Flauta Suave, Bolinha de Pedra e o especial de Soru reduzem em 1 todo dano recebido até o fim da batalha, sem acumular.
   - Dureza da Concha e Recarregar ficam ativos depois de usados.
   - Pedra sobre Pedra mantém o maior bônus de Defesa já rolado.
   - Ritmo Jump dá imunidade até o próximo turno do Bamburu.
   - Rasante Flamejante (perda de Vida) ignora Defesa e redução de dano, mas não a esquiva.
3. **Nimbaru**: ficha provisória com Vida 5, Ataque 5, Defesa 3, Carga 2 e o especial "Asas de Tempestade" (esquiva). A carta é montada na engine.
4. **Regras da demo**: duas ações por turno; 1D6 + Ataque contra 1D6 + Defesa; carga começa em 0, sobe +1 por habilidade e zera no especial; o convite após a vitória sempre dá certo.
5. **Bot Peralum**: na Lagoa Cristalina, ele aparece sobre a água depois da captura. Nas outras rotas, a Faunpedia recebe um registro remoto da Lagoa. Nos dois casos, fica um registro em "Registros".
6. **Efeitos das cartas de explorador**: guardados como dados e **desligados** na batalha.

## Artes
- **Originais usadas**: personagens, Faunpedia, Bot Peralum, os 6 iniciais (arte avulsa e carta), os selvagens com arte avulsa (Viridonte, Soru, Nimbaru, Pluvim, Pearlum, Brasatã e Carvoque, com estágios jovem e adulto), as cartas individuais de Sinfonix, Taturocha, Soru, Monolisco e Viridonte, a prancha das 14 espécies, as cartas de bioma, os ícones dos elementos e o laboratório.
- **Propostas a avaliar**:
  - Os sprites são poses únicas das ilustrações, com balanço, pulo e respiração feitos na engine.
  - Monolisco, Taturocha e Sinfonix foram recortados da carta individual.
  - Buterock, Trovandu, Quivolt, Bamburu e Ecolito foram recortados e **ampliados da prancha**, por isso estão em baixa resolução.
  - As trilhas usam a paisagem central de cada carta de bioma, ampliada para 1280×720.
- Para trocar uma arte, substitua o PNG com o mesmo nome em `assets/` (por exemplo `assets/fauns/trovandu.png`).

## Limitações conhecidas
- Não há som, porque o pacote não trouxe áudio.
- Não há sprites animados nem câmera própria do projeto. A cena é fixa em 1280×720 e escala para a janela.
- A carta impressa de Ponchetos ainda diz "Ponchitos" na arte; a interface sempre mostra Ponchetos.
- O catálogo lista Forjagro como Fogo, mas a demo segue o briefing e a carta: **Água**.

## Editar o mapa no Godot

O mapa do mundo agora é uma cena: **`scenes/mapa/mundo.tscn`**. Abra-a no Godot (duplo clique no
painel FileSystem) e use a aba **2D**. O jogo lê essa cena toda vez que abre (`data/config.json` →
`"mapa_editavel": true`; com `false` volta a gerar por código).

**Pintar (camadas TileMapLayer).** Clique na camada na árvore da cena e escolha o bloco na paleta
**TileMap**, embaixo. Lápis pinta, retângulo preenche, balde enche áreas, borracha apaga.
- **Terreno**: paredão, chão, trilha, capim, gramado, água (nessa ordem na paleta).
- **Biomas**: de qual bioma é cada bloco (cidade, floresta, vale, lagoa, penhascos, caldeira, cânion, mar).
  Aparece por cima, meio transparente; desligue em `MapaMundo → Mostrar Biomas` para ver o chão.
- **Objetos**: árvore, pedra, cristal, arbusto (a arte final muda conforme o bioma).
- **CercasV / CercasH**: cercas (madeira) e portões (amarelo) nas bordas entre blocos,
  vertical e horizontal. Apagar um trecho de cerca abre passagem.

**Arrastar (nós).** Ligue o ímã de encaixe (Use Snap, grade de 64) para alinhar aos blocos.
- **Predios**: casas, lojas, laboratório, arena, fonte. O retângulo vermelho é a área que bloqueia;
  o ponto verde é a porta. Mude `Larg`/`Alt` no Inspector. Duplicar (Ctrl+D) cria outro;
  troque o `Tipo` para usar outra arte (nome do arquivo em `assets/cidade/`, sem `.png`).
- **ObjetosCidade**: bancos, postes, flores, árvores da cidade etc. (`Bloqueia` = não dá para atravessar).
- **NPCs**: `Tipo` = loja, arena, trocas, jardineira ou exploradora.
- **Placas**: placas na saída de cada bioma (`Bioma` = qual).
- **Pontos**: `Inicio` (onde o jogo começa), `Centro` e `Centros/<bioma>` (usados no mapa e no objetivo).
- **PontosFauns**: adicione nós filhos com o script `scripts/world/mapa/ponto_faun.gd`
  (botão direito em PontosFauns → Add Child Node → Marker2D → arraste o script).
  `Raio` = área onde aparecem, `Maximo` = quantos ao mesmo tempo. Com pelo menos um ponto,
  os Fauns selvagens só aparecem perto dos pontos; sem nenhum, aparecem em qualquer lugar.

Salve com **Ctrl+S** e rode o jogo (F5).
Para recomeçar do mapa gerado: `godot --path . -- --congelar-mapa forcar` (apaga as edições).

## Lutas contra chefes

O puzzle do selo está desligado (`demo.selo.ativo`): depois das missões de amizade e captura,
basta ir até o chefe e desafiá-lo. Tudo fica em `data/config.json` → `demo.chefe` (valores PROVISÓRIOS):
- Mais forte: 3 níveis acima do seu Faun mais alto, vida ×4, +2 Ataque, +1 Defesa e quase não é empurrado.
- **Fúria em fases:** abaixo de 66% da vida fica mais rápido, avisa menos e volta com o especial pronto;
  abaixo de 33% ainda emenda golpes em sequência. A cada fase solta uma **onda de choque**: um círculo
  vermelho enche no chão e estoura — saia dele ou esquive na hora certa.
- **Vale o esforço:** XP ×3 para toda a equipe, +150 moedas de bônus, o loot do chefe (Cartinha Amarela,
  Azuis, fragmento) e o próximo bioma liberado.

## Sprites dos Fauns (Drive · Sprite Sheet → Fauns)

Os Fauns com folha de sprites andam nas 8 direções e animam golpes e reações; os outros continuam com
a ilustração parada. Folhas integradas: Bullmor (Bebê, Jovem, Adulto), Piglek (Bebê), Nimbaru (Bebê,
Jovem, Adulto — voa e fica pairando quando para), Pearlum (Bebê, saltinho) e o chefe Tyrex (Vale).
Valem para o parceiro, os selvagens, o chefe, a troca de Faun na luta e a mesa dos iniciais.

- Refazer: baixe as folhas do Drive numa pasta e rode `python3 tools/prep_sprites_fauns.py <pasta>`
  (recorta, limpa pontinhos, alinha os pés e gera `assets/fauns/sprites/` + `data/sprites_fauns.json`).
- `data/config.json` → `"sprites_fauns": false` volta às ilustrações paradas.
- **Provisório (confirmar):** folhas de golpes sem nome por linha seguem esta ordem — 6 linhas:
  ataque básico, habilidade 1, 2, 3, especial, esquiva (como os arquivos do Bullmor Bebê);
  4 linhas: habilidade 1, 2, 3, especial (o ataque básico usa a habilidade 1).
  Reações (4 linhas): parado, alegre (vitória), dano, derrota.
- Ainda não usados: as folhas de efeitos (raios, ondas) e "Ondas Elétricas – Corpo" do Nimbaru Adulto.
- Teste: `-- --sprites-teste shots=pasta`.

## Jogo salvo e próximos biomas

- **Salvar:** o jogo grava sozinho no mapa a cada 15 s (`autosalvar_segundos`), ao concluir missões,
  ao vencer um chefe, ao abrir o menu de pausa e ao fechar o jogo, trocar de app ou de aba.
  Não grava no meio de luta ou de cena. No menu principal, **Continuar** volta ao mesmo ponto do mapa
  com equipe, itens, moedas, Pasta, Faunpedia e missões (o resumo mostra explorador, bioma e equipe).
  O arquivo fica em `user://salvo.txt` (no navegador, no armazenamento do próprio site).
- **Próximo bioma:** vencer o chefe libera o bioma vizinho; os já liberados continuam abertos. O novo
  bioma tem as mesmas missões (amizade, captura em combate, selo) e o chefe dele. A ordem é
  `ordem_biomas` em `data/config.json` (provisório: volta no sentido horário do mapa —
  Penhascos → Caldeira → Vale → Lagoa → Cânion → Floresta → Penhascos). Depois do último chefe vem a tela final.
- Teste: `-- --salvar-teste shots=pasta`.

## Relevo 3D (Terrain3D)

O chão do mundo é um relevo de verdade feito com o addon **Terrain3D** (`addons/terrain_3d`, v1.1.0):
morros na Floresta, campos suaves no Vale, montanhas em degraus com neve nos Penhascos, vulcão com
cratera na Caldeira, mesas no Cânion, praias de areia na costa, rios que descem até o mar com
cachoeiras, riachos, pontes de madeira e mata densa. As estradas cortam o relevo em **rampas**, e
cada bioma tem passagens abertas a partir do anel de estradas (os pilares marcam a entrada).

Como funciona: o mapa 2D continua sendo a regra do jogo (onde se anda, capim, objetos). Um gerador
lê esse mapa e cria as alturas, as texturas e a água; quando o terreno fica íngreme demais vira
paredão, e trechos que ficariam isolados ganham uma rampa ou uma pinguela.

**Refazer o relevo depois de editar o mapa** (precisa de Python 3 com `numpy`, `scipy` e `pillow`):
1. `godot --path . -- --exportar-mapa2d` → salva `terreno3d/fonte/mapa_2d.json`
2. `python3 tools/gerar_relevo.py terreno3d/fonte/mapa_2d.json terreno3d` → alturas, texturas, água
   (mostra quanto de cada bioma dá para andar e salva `terreno3d/fonte/previa.png`)
3. `godot --path . -- --importar-relevo` → grava `terreno3d/dados` e `terreno3d/assets.res`

Texturas do chão: `python3 tools/gerar_texturas_relevo.py` refaz `terreno3d/texturas` a partir das grades
2D sem o quadriculado das peças. As transições (biomas, capim, areia, trilhas, neve, paredões) são
degradês com borda irregular; `"relevo_mistura_nitidez"` (padrão 0,25) deixa a mistura mais macia ou mais seca.

**Árvores 3D** (Drive · Assets Cenário Árvore): os modelos GLB ficam em `assets/arvores/` e entram
em parte das antigas matas — Floresta (árvore antiga, trepadeiras, pinheiro), Lagoa (salgueiro;
palmeira perto do mar; mangue na beira da água), Cânion (baobá, árvore retorcida, cacto florido) e,
na Cidade, cerejeiras (ampla e compacta) onde ficavam as árvores antigas. A altura de cada modelo fica em
`arvores_3d.alturas`.

**Grama 3D** (Drive · Assets Cenário Grama): cada bloco de capim ganha tufos 3D com as cores do bioma
(`"grama_3d"`); o vento balança e as lâminas abrem quando o explorador passa. O bloco do tronco bloqueia a passagem;
quando o explorador passa atrás de uma árvore, a copa fica vazada em xadrez. Ajustes em
`data/config.json` → `"arvores_3d"` (espaçamento por bioma, escala, raio da transparência).

**Fase 2,5D:** `data/config.json` → `"limpeza_2_5d"` tira todas as árvores e, na cidade, tudo que não é casa
(lojas, laboratório, arena, fonte, enfeites, placas) — sem deixar paredes invisíveis — até chegarem as artes novas.

Ajustes: `data/config.json` → `"terreno3d": false` volta ao chão plano antigo;
`"camera_relevo_recuo"` (padrão 1.3) afasta a câmera. Teste: `-- --relevo-teste shots=pasta`
confere se todo bioma é alcançável a pé, se cada passagem dá para atravessar andando e tira fotos.
Na versão web o export usa `variant/extensions_support` (o Terrain3D é uma GDExtension).

## Jogar a demo (laboratório → primeiro chefe)

1. Abra a pasta no Godot 4.7 e aperte **F5**. No navegador: https://gabrielcamargols.github.io/F-W/
2. **Nova aventura** → escolha o explorador → no laboratório, fale com o Dr. Felps (licença) → escolha o primeiro Faun na mesa → escolha o bioma no mapa.
3. No bioma, siga o painel de **Missões**:
   - **Faun hostil**: ele ataca ao te ver. Na 1ª luta, esquive quando o chão ficar vermelho. Depois de vencer, use **Lançar carta**.
   - **Faun tranquilo ou curioso**: chegue perto e aperte **E** (Aproximar). Dê carinho, petisco, fruta ou presente até o vínculo chegar a 100 e use **Lançar carta**.
   - **Selo do chefe**: leia a placa, depois toque nos pedestais ☾ → ☀ → ★. É preciso ter na equipe um Faun nativo do bioma.
   - **Chefe**: aperte **E** perto dele. Se um Faun cair, escolha o próximo.
4. **Controles no PC**:
   - **WASD**: move o Faun.
   - **Mouse**: mira.
   - **Clique esquerdo ou J**: ataque.
   - **1, 2, 3**: habilidades.
   - **Q**: especial.
   - **Clique direito ou Espaço**: esquiva.
   - **X**: foge.
   - **E**: interage.

   No celular, use o joystick e os botões da tela.
5. Teste automático do fluxo inteiro: `godot --path . -- --demo-teste inicial=piglek bioma=vale shots=/tmp/demo`

## Núcleo do combate (Doc. de Design §2–3)
- **Ataque leve**: toque/clique rápido (J). **Ataque pesado**: segure o ataque ~0,35 s e solte (anel amarelo mostra a carga). Custa mais estamina, empurra mais, tira muita postura e **interrompe o aviso** do inimigo (exceto chefes).
- **Aparar (parry)**: botão "Aparar" (Shift/P, ou botão do meio do mouse). Janela curta (0,18 s): o golpe é anulado, o atacante perde muita postura e fica aberto ~0,9 s. Errou o tempo = fica exposto um instante.
- **Postura**: barra amarela abaixo da vida. Zerou = **Atordoado** (2,2 s; chefe 2,6 s), dano ×1,5 nele. Volta devagar se ninguém pressionar; após o atordoamento volta pela metade. Empurrado contra obstáculo também perde postura.
- **Sensação de impacto**: flash branco, hitstop (~4 quadros) em pesado/crítico/aparar/quebra, squash & stretch, ~6 partículas na direção do golpe, números maiores e dourados em crítico, tremor de câmera só em golpes fortes, sons sintetizados com variação de tom e camada grave (troque por `assets/sons/<nome>.wav`).
- Todos os números (provisórios) em `data/config.json` → `batalha_campo.nucleo`.
- Teste: `-- --nucleo-teste shots=/tmp/x`.

## Área do chefe
- O lugar do chefe é escolhido só entre blocos **alcançáveis a pé desde a cidade** (busca em largura que respeita penhascos, água e cercas), o mais perto possível do fundo do bioma e numa área aberta. Árvores 3D de dentro da arena são removidas.
- Para achar: **seta vermelha com coroa** na borda da tela com a distância ("Chefe · 28 m"), **coroa no minimapa**, **coroa sobre o chefe**, **anéis dourados no chão** da arena e uma **coluna de luz** (some de perto). Desligar: `demo.chefe.seta` / `demo.chefe.farol` = false.
- Teste: `-- --chefe-acesso-teste shots=/tmp/x` (verifica os 6 biomas).

## Chão cartoon (procedural)
- `python3 tools/gerar_texturas_cartoon.py` gera todas as texturas do relevo (512 px, repetíveis) a partir das cores de `data/paleta_biomas.json`: cor chapada, manchas em forma de nuvem (claras e escuras, borda nítida), tufinhos de capim desenhados, trilha de lajotas arredondadas com rejunte e luz/sombra na borda, paredão em faixas. Estilos por bioma: capim (floresta, vale), areia com ondinhas (lagoa), neve (penhascos), basalto com rachaduras e lava (caldeira), terra com pedrinhas (cânion). Depois: abrir o Godot (ou `--import`).
- O gerador antigo (`gerar_texturas_relevo.py`, a partir das grades 2D) continua no repositório.

## Ícones do jogo (Drive › Icones)
- `python3 tools/prep_icones.py <pasta>` tira o fundo, recorta e grava em `assets/icones/` (256 px). `HudFW.icone(nome)` acha esses ícones e os desenha sem tingir; `HudFW.bb_icone(nome, tam)` põe um ícone no meio de um texto com BBCode.
- Onde cada um aparece:
  - **chefe** (Icone_Boss): minimapa, seta na borda da tela, marca sobre o chefe e painel da luta ao lado do nome.
  - **chefe_final** (Icone_Final_Boss): mesmos lugares, para o bioma escolhido em `demo.chefe.final` (vazio por enquanto, falta decidir qual chefe é o final).
  - **minichefe** (Icone_Miniboss): já incluído, entra quando o mini-chefe for implementado.
  - **especial** (Icone_Habilidade-Especial): botão do Especial na luta e "Carga do especial" na Faunpedia.
  - **mapa** (Icone do mapa): título do Mapa das Regiões e aba da área na cidade.
  - **explorador** (Icone_Explorador): Licença de Explorador.
  - **missoes** (Icones_Missoes): painel de missões.
  - **xp** (Icone_XP): resumo depois da luta e barra de XP da Faunpedia.
  - **vinculo** (Icone_Vinculo): resumo da luta, menu de aproximação e Faunpedia.
  - **Icones_Cartihas**: as 4 Cartinhas já estavam em uso (`assets/itens/carta_*.png`).

## Mapa do desenho do Gah
O mundo segue o desenho do Gah (`tools/desenho/mapa_desenho_gah.jpg`):
- **Floresta** no noroeste, **Penhascos** no norte, **Caldeira** no nordeste, **Vale** no leste com dois lagos, **Cânion** no sudoeste e **Cidade Central** no meio. Ao sul da cidade há mar com as ilhas: **Ilha da Lagoa** (a grande), **Ilha Domini** (chefe da Lagoa) e a **Ilhota**, que tem um baú secreto. Também há rochas no mar.
- Os rios do desenho viram rios de verdade, com cachoeiras onde descem do alto até o mar. A cachoeira do cânion fica no lugar marcado no desenho.
- **Só se passa de um bioma para outro pela cidade.** Os rios e paredões separam os biomas, e toda trilha sai da praça.
- **Porto:** há um píer ao sul da praça com um barco. "Pegar o barco" leva para qualquer ilha, e os cais das ilhas trazem de volta.
- O chefe da Lagoa fica na Ilha Domini (`demo.chefe.ilha`).
- O baú da Ilhota é provisório (`itens_regras.loot_ilhota`): 1 Cartinha Amarela e 50 moedas, a confirmar.
- O Mapa das Regiões do laboratório usa `assets/mapa_regioes.png`, desenhado a partir do mapa.

Como refazer o mapa depois de mudar o desenho:
1. `python3 tools/mapa_do_desenho.py`. Ajuste `TELA` (recorte do print) se o desenho mudar de posição. Gera `data/mapa_desenho.png` (uma classe por bloco) e `data/mapa_desenho.json` (porto, cais da Domini, cachoeira, nomes das ilhas).
2. `python3 tools/render_mapa_regioes.py` refaz a ilustração do Mapa das Regiões.
3. Relevo 3D: rode os três passos da seção Relevo 3D (`--exportar-mapa2d`, `gerar_relevo.py`, `--importar-relevo`).
- **Editar no Godot:** o mapa do desenho foi salvo como cena editável, `scenes/mapa/mundo.tscn` (`"mapa_editavel": true`). Pinte terreno, biomas e água nas camadas e arraste os nós Pontos/Porto e Ilhas/<id> (o cais de cada ilha). Depois de mudar terreno, biomas ou água, refaça o relevo 3D (passos `--exportar-mapa2d` → `gerar_relevo.py` → `--importar-relevo`).
- Para gerar a cena de novo a partir do desenho: `godot --path . -- --congelar-mapa forcar`. Isso apaga as edições feitas na cena. Para voltar ao mapa em anel, apague `"desenho"` em `data/mundo.json` e congele de novo.
- Teste: `-- --mapa-desenho-teste shots=/tmp/x`

## Barco 3D
- O modelo é `assets/barco/Faun_World_Barco_Cartoon.glb`, de Drive › Forward Assets. Fica na linha d'água ao lado de cada cais, com a proa para a água aberta, e balança de leve.
- `barco.distancia_cais` e `barco.escala` ficam em `data/config.json`.
- Os cais das ilhas ficam em pontas com água aberta, longe do píer do porto. A arena do chefe fica a pelo menos 8 blocos de um cais.

## HUD universal (briefing "HUD universal e Cânion")
- **Tema único** em `scripts/ui/hud_fw.gd`, válido no jogo todo e sem variante por bioma. Usa base azul-petróleo `#17383F`, superfície `#224A52`, texto creme `#FFF3D8` e turquesa `#63D6C5` para foco e aliado. O âmbar `#F3B85A` só marca carga e recompensa, e o salmão marca alerta e adversário. Mude as cores ali e vale para tudo.
- **Exploração:** o objetivo mostra só a missão atual, em uma linha. A lista completa e o minimapa abrem sob demanda (clique no objetivo, botão Mapa ou tecla M).
- **Batalha:**
  - O status de cada lado é compacto (ícone, barra e número; o aliado tem filete turquesa e o adversário, salmão), e missões e mapa ficam escondidos.
  - Itens, Cartinhas e Fugir viraram ícones (R, C e X no PC).
  - Os avisos vão para a faixa de cima.
  - A faixa de atalhos aparece só no começo (F1 mostra de novo).
- **PC × toque:** no PC os controles de luta são 72% menores (`batalha_campo.hud_pc_escala`). No toque continuam no tamanho de dedo.
- **Fauns em primeiro plano:**
  - Sombra de contato e anel embaixo de cada combatente (turquesa para o seu Faun, salmão para o adversário).
  - O explorador fica translúcido na luta (`explorador_alfa_luta`).
  - Copas de árvore na linha da câmera somem em xadrez.
  - No Cânion o capim baixa numa clareira (`clareira_biomas`).
- **Cânion:**
  - Trilha menos brilhante (`gerar_texturas_cartoon.py`).
  - Capim de folhas largas (`grama_3d.biomas.canion.folhas_largas`).
  - Monumento Bräunt em blocos de cor no mapa (`assets/chefes/braunt_blocos.png`, `tools/simplificar_monumento.py`). A carta continua com a arte oficial.
- Teste: `-- --hud-canion-teste shots=/tmp/x` (Cânion e Vale), e com `--toque` para o modo de toque.

## Laboratório e carta inicial
- Ordem: fale com o Dr. Felps (licença) → a bancada libera "Escolha sua carta inicial" → prévia da carta (frente) → "Escolher esta carta". Também dá para trocar de carta ou voltar sem escolher. A escolha só vale uma vez.
- Componente único da carta: `scripts/ui/carta_faun.gd`. Usa a carta oficial de `data/fauns.json` (`carta`); se faltar, avisa no console e monta uma frente com a arte oficial. A bancada é `scripts/ui/bancada_cartas.gd`, no tema da HUD.
- Teste: `-- --lab-teste shots=/tmp/x`

## Transição parado ↔ andando (Gah)
- Folha `assets/exploradores/gah_transicao.png`, do Drive (Gah_Transicao_Caminhada_Parado_8_Direcoes): 3 quadros por direção, 8 direções.
- Quando o Gah começa a andar, a transição toca de trás para a frente antes da caminhada. Quando ele para, toca na ordem da folha. Ligar ou desligar em `data/exploradores.json` → `gah.anims.transicao` (`ao_comecar`, `ao_parar`, `fps`).
- Teste: `-- --transicao-teste shots=/tmp/x`
