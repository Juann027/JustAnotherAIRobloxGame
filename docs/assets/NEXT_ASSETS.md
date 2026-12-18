# Próximos modelos 3D e texturas (depois de A01–A06)

Medido no mapa em 2026-12-17 (`map/AuthoredMap.rbxm`, build 0.7.4b). Os 55 modelos de A01–A06 cobriram o que o jogador pega (comida, ferramentas, equipamento) e alguns móveis. O cenário onde ele anda ainda é feito de blocos: no supermercado, nenhuma peça tem textura nem modelo próprio (1315 partes); no abrigo, só a sala tem textura (23 de 1837 partes).

Esta lista vai do que o jogador mais vê para o que ele menos vê. Ela não muda jogabilidade: cada modelo substitui um bloco que já existe, no mesmo lugar e do mesmo tamanho.

## Regras do pacote (iguais às de A01–A06)
- FBX, em metros, escala real, Y para cima, frente para +Z, origem no centro da base.
- Uma textura (atlas) por modelo. Low-poly no mesmo estilo dos lotes anteriores.
- Peças que se mexem ficam separadas, com marcadores `_Hinge` (como na geladeira e no guarda-roupa).
- Nome `Axx_yy_Nome.fbx`. 1 stud = 0,28 m (medidas abaixo em studs e em metros).
- Tamanho = largura × altura × profundidade, olhando o modelo de frente.

## A07 — Supermercado (prioridade 1: está em toda a tela)

| ID | Modelo | No mapa | Tamanho (studs) | Tamanho (m) | Observações |
|---|---|---|---|---|---|
| A07_01 | Geladeira vertical de porta de vidro | 24 | 6,0 × 8,5 × 4,1 | 1,68 × 2,38 × 1,15 | 2 portas de vidro (peças separadas, com `_Hinge`); interior com 4 prateleiras; luz interna apagada. É o bloco que mais se repete. |
| A07_02 | Gôndola dupla face (módulo) | 8 corredores de 60,8 de comprimento | 7,6 × 8,0 × 4,0 por módulo (8 módulos por corredor) | 2,13 × 2,24 × 1,12 | **Topo das prateleiras a 2,4 / 4,2 / 6,0 studs do chão (0,67 / 1,18 / 1,68 m)**: os produtos ficam nessas alturas. Base fechada embaixo. Uma ponta de gôndola (end cap) separada seria ótimo: A07_02b, 4,0 × 8,0 × 2,0. |
| A07_03 | Estante de parede metálica | 11 | 8,0 × 7,0 × 2,0 | 2,24 × 1,96 × 0,56 | Topo das 4 prateleiras a 0,5 / 2,6 / 4,8 / 6,9 studs (0,14 / 0,73 / 1,34 / 1,93 m). |
| A07_04 | Caixa registradora (balcão inteiro) | 6 | 6,6 × 10,2 × 12,0 | 1,85 × 2,86 × 3,36 | Balcão com esteira, registradora, expositor de doces e poste com número do caixa (altura total 10,2 inclui o poste). |
| A07_05 | Carrinho de compras | 9 | 2,4 × 3,9 × 3,9 | 0,67 × 1,09 × 1,09 | Um pouco enferrujado; serve tombado também. |
| A07_06 | Porta-palete (2 vãos) | 8 | 18,6 × 12,5 × 4,5 | 5,21 × 3,50 × 1,26 | Estrutura laranja/azul gasta; 2 níveis de longarina. As caixas em cima são outro modelo (A09_03). |
| A07_07 | Banca de hortifrúti | 6 | 8,0 × 2,9 × 10,0 | 2,24 × 0,81 × 2,80 | Banca inclinada de madeira ou metal, vazia ou com caixotes. |
| A07_08 | Carro sedã abandonado | 3 no estacionamento + 1 na rua do abrigo | 6,6 × 4,1 × 14,0 | 1,85 × 1,15 × 3,92 | Anos 90, pneus murchos, vidros sujos. Uma versão serve para os 4. |

## A08 — Abrigo: móveis dos cômodos (prioridade 2)

Cada cômodo do abrigo tem estados: Trancado, nível 1, nível 2 e nível 3. Os móveis abaixo aparecem quando o jogador melhora o cômodo, então todos aparecem durante uma partida.

| ID | Modelo | Onde | Tamanho (studs) | Tamanho (m) |
|---|---|---|---|---|
| A08_01 | Fogão antigo | cozinha | 2,3 × 3,1 × 2,9 | 0,64 × 0,87 × 0,81 |
| A08_02 | Armário de parede de cozinha | cozinha | 2,9 × 2,5 × 1,2 | 0,81 × 0,70 × 0,34 |
| A08_03 | Rack de TV | sala | 6,0 × 2,4 × 2,0 | 1,68 × 0,67 × 0,56 |
| A08_04 | Criado-mudo | quarto | 2,0 × 2,2 × 2,0 | 0,56 × 0,62 × 0,56 |
| A08_05 | Cômoda | quarto secundário, quarto de hóspedes | 5,0 × 3,4 × 1,8 | 1,40 × 0,95 × 0,50 |
| A08_06 | Escrivaninha | escritório | 8,0 × 2,8 × 4,0 | 2,24 × 0,78 × 1,12 |
| A08_07 | Mesa de rádio (com equipamento) | escritório nível 3 | 5,0 × 2,8 × 3,0 | 1,40 × 0,78 × 0,84 |
| A08_08 | Bancada de trabalho (módulo) | garagem (9 de comprimento), oficina (12) | 3,0 × 3,0 × 2,6 por módulo | 0,84 × 0,84 × 0,73 |
| A08_09 | Painel de ferramentas (pegboard) | garagem | 9,0 × 4,0 × 0,2 | 2,52 × 1,12 × 0,06 |
| A08_10 | Torno de bancada | oficina | 1,0 × 0,8 × 1,4 | 0,28 × 0,22 × 0,39 |
| A08_11 | Estante metálica do abrigo | 11 (despensa, depósito, garagem, escritório, sala de jantar) | 6,0 × 7,0 × 1,8 | 1,68 × 1,96 × 0,50 |
| A08_12 | Caixote de madeira | 5 | 2,6 × 2,0 × 2,2 | 0,73 × 0,56 × 0,62 |
| A08_13 | Barril/tambor metálico | 3 (despensa, reservatório) | 2,4 × 3,2 × 2,4 | 0,67 × 0,90 × 0,67 |
| A08_14 | Maca dobrável (cot) | enfermaria | 3,5 × 2,0 × 8,0 | 0,98 × 0,56 × 2,24 |
| A08_15 | Armário de remédios de parede | enfermaria | 4,0 × 6,0 × 0,8 | 1,12 × 1,68 × 0,22 |
| A08_16 | Beliche | abrigo reforçado | 3,8 × 5,0 × 7,4 | 1,06 × 1,40 × 2,07 |
| A08_17 | Caixa de disjuntores | sala elétrica | 4,0 × 4,0 × 0,6 | 1,12 × 1,12 × 0,17 |
| A08_18 | Banco de baterias | sala elétrica nível 2 | 8,0 × 2,4 × 2,2 | 2,24 × 0,67 × 0,62 |
| A08_19 | Cisterna / caixa d'água | reservatório nível 2 | 8,0 × 5,0 × 4,0 | 2,24 × 1,40 × 1,12 |
| A08_20 | Caldeira (fornalha) | porão | 4,0 × 6,5 × 2,4 | 1,12 × 1,82 × 0,67 |
| A08_21 | Aquecedor de água | porão | 3,0 × 6,0 × 2,4 | 0,84 × 1,68 × 0,67 |
| A08_22 | Colchonete de dormir | quarto | 3,0 × 0,2 × 7,0 | 0,84 × 0,06 × 1,96 |
| A08_23 | Caixa plástica com etiqueta | depósito | 5,0 × 1,2 × 1,3 | 1,40 × 0,34 × 0,36 |

Estantes que recebem os seus produtos (A08_11) têm prateleiras em alturas fixas. Antes de modelar, eu passo as alturas de cada uma (variam entre 5 e 10 studs de largura). Uma largura só serve: eu estico na largura.

## A09 — Kits que se repetem muito (prioridade 1, baratos)

| ID | Modelo | No mapa | Tamanho (studs) | Tamanho (m) | Observações |
|---|---|---|---|---|---|
| A09_01 | Barricada de tábuas na porta | 12 (todas as portas de cômodos trancados) | 5,2 × 8,0 × 1,0 | 1,46 × 2,24 × 0,28 | Tábuas pregadas em X/diagonal sobre um vão de porta. Muito visível: todo cômodo trancado mostra uma. |
| A09_02 | Pilha de entulho (3 variações) | 26 (13 no mercado, 13 no abrigo) | 5,0 × 0,6 × 4,5 | 1,40 × 0,17 × 1,26 | Restos no chão: papel, embalagens, cacos, tábuas. Três formatos diferentes para não repetir. |
| A09_03 | Pilha de caixas de papelão | 8 | 2,3 × 3,9 × 1,9 | 0,64 × 1,09 × 0,53 | 2–3 caixas empilhadas e amassadas. |
| A09_04 | Estante tombada / colchão virado / tábua de teto caída | 1 de cada (estados "Trancado" e "Danificado") | 6 × 6 × 2 / 5 × 0,8 × 7,6 / 8 × 0,4 × 3 | — | Opcional: mostram o cômodo destruído. |

## A10 — Exterior (prioridade 3: grande, mas vista de longe)
- Casa vizinha (4 no mapa, cerca de 42 × 21 × 37 studs): uma casa de dois andares abandonada, janelas tapadas. Pode ser só a fachada que dá para a rua.
- Portão da expedição (9,8 × 4,6 × 2,5): portão de tela/arame com corrente.
- Cerca de madeira do jardim, em módulo de 8 studs.
- Coleta de água: calha, tambores e caixa d'água (área de 16 × 27 × 31).

**Fora desta lista, de propósito:**
- Paredes, pisos e escadas: ficam melhores com textura do que com modelo.
- Portas e janelas: são peças de jogabilidade (abrir, trancar, barricar). Trocá-las exige cuidado separado.

---

# Texturas

## Já geradas, que eu aplico sem pedir nada novo
| Arquivo (do seu pacote) | Onde vai |
|---|---|
| mat_concrete_stained | porão, garagem, calçada (a mancha de mofo repete muito: eu quebro a repetição) |
| mat_carpet_old | quartos (secundário e de hóspedes) |
| mat_metal_shelf | estantes do abrigo e do supermercado |
| mat_tile_store | piso do supermercado (eu corrijo a emenda visível) |
| decal_limit_sign, decal_store_sign | supermercado |
| decal_note_handwritten, decal_tally_wall, decal_grime_corner | abrigo (porão, depósito, corredor) |
| decal_window_covered | vitrines do supermercado (não é janela de jogo) |
| screen_static | TV quando não há transmissão |

`mat_fabric_sofa` não é necessária: o sofá já é o seu modelo.

## Faltam (prompts para o GPT)

**Feito em 0.7.4c (2026-12-17):** as 12 + 10 abaixo foram geradas, importadas e aplicadas no mapa. Os prompts ficam para referência.
Gere cada uma separada, em PNG 1024 × 1024. Cole o bloco de estilo antes de cada pedido.

**Bloco de estilo (materiais):**
> Seamless tileable texture, square 1024x1024, top-down orthographic view, flat even lighting, no shadows, no perspective, no objects, no text. Grounded realistic surface for a low-poly 1990s rural survival horror game: slightly desaturated, muted greens/browns/greys, worn and neglected but not gory. Edges must tile perfectly on all four sides.

**Bloco de estilo (decalques):**
> Single isolated graphic on a fully transparent background (PNG with alpha), square 1024x1024, flat frontal view, even lighting, no background, no shadow, no frame around the image. 1990s analog horror mood: faded, slightly dirty, photocopied or weathered look. Any text must be spelled exactly as given.

Materiais:
1. **mat_linoleum_kitchen**: old checkerboard linoleum floor, cream and faded green squares 30 cm, scuffs, yellowed wax, one curling seam.
2. **mat_wall_paint_peeling**: interior plaster wall painted pale beige-grey, paint peeling in small flakes, faint water streaks, nail holes.
3. **mat_ceiling_stained**: interior textured ceiling (popcorn plaster), off-white, brown water rings and grey dust, very low contrast.
4. **mat_siding_weathered**: horizontal painted wooden house siding (clapboard), faded white-grey paint flaking to bare wood, dirt near the bottom, boards 15 cm tall.
5. **mat_roof_shingles**: dark grey asphalt roof shingles, some curled and missing, moss in places.
6. **mat_asphalt_cracked**: old parking lot asphalt, grey, cracks with dry weeds, oil stains, faded paint flecks.
7. **mat_cinderblock_painted**: painted cinder block wall, off-white supermarket paint, grime at the bottom, chipped corners.
8. **mat_ceiling_tiles**: commercial drop-ceiling tiles in a metal grid, 60 cm squares, a few stained yellow, one missing dark gap.
9. **mat_metal_rusty**: painted sheet metal, olive-grey paint worn through to orange rust at edges and scratches.
10. **mat_plywood**: weathered plywood board, grey-brown, visible layers at edges, nail holes, rain stains.
11. **mat_cardboard**: corrugated cardboard box surface, brown, creases, tape residue, water damage spots.
12. **mat_dirt_dead_grass**: yard ground, packed dry dirt with patches of dead yellow grass and small stones.

Decalques:
1. **decal_aisle_sign**: hanging supermarket aisle sign, rectangular, faded red header strip, white panel, text "AISLE 3 · CANNED GOODS · SOUP" in a plain 1990s sans-serif font. (Peça também versões com "AISLE 1 · BEVERAGES · WATER", "AISLE 2 · SNACKS · COFFEE", "AISLE 4 · HOUSEHOLD · TOOLS", "AISLE 5 · PHARMACY".)
2. **decal_price_strip**: a horizontal shelf price strip, yellow plastic, small faded price labels, some missing, long thin shape (centered in the square).
3. **decal_missing_poster**: photocopied missing person poster, header "MISSING", a blurred grey photo with an unrecognizable face, tear-off phone number strips at the bottom, one strip torn off.
4. **decal_spray_do_not_open**: red spray paint stencil text "DO NOT OPEN" with drips, on transparent background.
5. **decal_floor_footprints**: a trail of dirty muddy shoe prints walking forward, top-down.
6. **decal_handprints_glass**: smudged handprints and finger streaks as on dirty glass, light grey, semi-transparent.

## Como entregar
Mesma rotina do piloto:
1. Você gera e me manda os arquivos.
2. Eu reviso, corrijo emendas e tamanhos e salvo em `assets/textures/<lote>/`.
3. Você importa pelo **Asset Manager → Importar**. Não use o envio de imagem do Assistant, porque as imagens não aparecem como textura.
4. Eu coloco os IDs no código e confiro no Studio.

Os modelos 3D seguem a rotina de A01–A06: você manda os FBX, eu importo no Studio com o seu OK e integro.

---

# O que falta depois do lote 2 (2026-12-17)

Visto ao vivo depois do lote 2: as paredes, tetos, pisos especiais, telhados e o chão de fora já têm textura. O que ainda parece "bloco" é **forma**, não superfície: gôndolas, geladeiras, caixas registradoras, móveis do abrigo. Textura não resolve forma.

## 1. Texturas que você já gerou e ainda não foram usadas (nada novo para gerar)
Estão em `assets/source/textures/`. Eu processo (emendas, tamanhos) e você importa 11 arquivos pelo Asset Manager. Em ordem de impacto:
1. **mat_metal_shelf**: gôndolas e estantes (o maior objeto liso que o jogador vê no mercado).
2. **mat_tile_store**: piso do supermercado (a maior área do jogo).
3. **mat_concrete_stained**: pisos do porão, da garagem, do depósito do mercado e a entrada de carro.
4. **mat_carpet_old**: quartos e escritório.
5. **decal_window_covered**: as duas vitrines quebradas do mercado.
6. **decal_store_sign, decal_limit_sign, decal_note_handwritten, decal_tally_wall, decal_grime_corner, screen_static**: detalhes.

## 2. Ganho sem enviar nada
A madeira do piso e a madeira pintada do piloto podem ir para o corredor, a sala de jantar, o corredor de cima e os batentes das portas. São IDs que já existem.

## 3. Modelos 3D: sim, agora é a hora
Para o supermercado deixar de ser blocos, a ordem é: **A07_02 gôndola** (8 corredores), **A07_01 geladeira de porta de vidro** (24), **A07_04 caixa registradora** (6) e **A09_01 barricada de porta** (12, todo cômodo trancado mostra uma). Depois, A08 (móveis do abrigo) e A09_02 (entulho).

## 4. Texturas novas: não preciso de nenhuma agora
Só depois dos modelos, se faltar algo. Os mapas de relevo (normal e roughness) do lote 2 continuam opcionais. Se quiser relevo, vale a pena só em revestimento, blocos e telhado (6 imagens). O asfalto rachado e a terra com grama seca foram testados no mapa e recusados (2026-12-17): o chão de fora ficou com os materiais padrão. Se um dia quiser outro, peça com o padrão mais miúdo e menos manchado.

## 5. Conserto pendente (de 0.7.4a)
A lata de sopa (A01_03), o martelo (A03_02) e a corda (A03_10) têm uma textura que o Studio não carrega. Precisa reimportar esses três FBX (envio para a sua conta, com o seu OK).
