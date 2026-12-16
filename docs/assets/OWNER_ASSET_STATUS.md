# Status dos 55 modelos do dono (lotes A01–A06) — 0.7.4a

Gerado por `lune run tools/assets/status_table.luau`. As colunas "integrado" e "bloqueado" vêm da tabela `LIVE` desse script, escrita à mão depois da última checagem ao vivo no Studio.

**Legenda.** *disponível*: o FBX original está no repositório, sem uso no jogo ainda. *preparado*: registrado em `src/shared/Assets/AssetRegistry.luau`, ligado ao mapa, aos itens e às prateleiras. *importado*: o `.rbxm` com MeshParts enviadas existe; ainda precisa ser conferido no Studio. *integrado*: o cliente teve o modelo no mundo durante um Play no Studio (num item coletável, num ponto do mapa ou numa prateleira). *bloqueado*: não dá para seguir sem uma decisão ou ação de alguém.

**Resumo (checagem ao vivo de 2026-12-16).** 55 importados pelo Studio (ids de asset gerados pelo próprio Studio na conta do dono, nenhum inventado) e **55 integrados**. As duas mochilas altas (`A04_02_AdvancedBackpack`, 1,97 stud; `A04_09_TravelerPack`, 2,12) estavam bloqueadas porque nenhuma prateleira de equipamento tinha altura útil para elas (1,90); por decisão do dono, as duas estantes de equipamento do depósito do abrigo passaram de 7 para 8,2 studs (2,30 de altura útil por nível). Como foi conferido:

- Contagem no cliente em Play (`build/owner_synced.rbxl`): 55 dos 55 modelos estavam no mundo; 33 pontos do mapa vestidos; 428 de 430 volumes de prateleira vestidos com 2730 modelos; 53–60 FPS conforme a vista da câmera (pior quadro entre 19,6 e 32,7 ms).
- Vistos em captura de tela: corredores de enlatados, bebidas/água e salgadinhos; as duas estantes de equipamento mais altas no depósito do abrigo, com mochilas, lanternas e rádios, sem cobrir a janela; sofá virado para a sala; cozinha (geladeira, mesa, cadeira); canto da TV (escuro, mas no lugar); a caixa de pregos no supermercado com o contorno de foco.
- Os outros modelos foram confirmados pela contagem, não um por um na tela.
- Os 2 volumes vazios são o tampo das estantes de equipamento (0,55 stud de altura útil): nenhum modelo cabe neles.
- As prateleiras `personal` (8) estão nos quartos de nível 2 do abrigo (sala de jantar e escritório); só aparecem depois da melhoria do cômodo, então não foram vistas ao vivo. Os modelos delas também estão nas prateleiras `household`, onde foram vistos.

As contagens entre parênteses são quantos volumes de prateleira usam aquele grupo (pool). Coletáveis que também aparecem nas prateleiras são só decoração lá: sem prompt, sem ItemId, sem colisão, sem foco, criados no cliente. A quantidade de loot (24 slots no supermercado) e a economia não mudam.

Pré-visualização de todos os modelos (render Cycles dos FBX originais, frente para a câmera): [owner_models_contact_sheet.jpg](owner_models_contact_sheet.jpg).

| Modelo | Lote | Tipo | Onde aparece no jogo | Status |
|---|---|---|---|---|
| A01_01_CannedBeans | A01 | Coletável | item `canned_beans` (onde o item aparece no mundo + prévia no inventário); prateleiras: canned (75) | integrado (visto no Studio em 2026-12-16) |
| A01_02_WaterBottle | A01 | Coletável | item `water_bottle` (onde o item aparece no mundo + prévia no inventário); prateleiras: beverages (73), water (51) | integrado (visto no Studio em 2026-12-16) |
| A01_03_CannedSoup | A01 | Coletável | item `canned_soup` (onde o item aparece no mundo + prévia no inventário); prateleiras: canned (75), soup_dry (41) | integrado (visto no Studio em 2026-12-16) |
| A01_04_WaterGallon | A01 | Coletável | item `water_gallon` (onde o item aparece no mundo + prévia no inventário); prateleiras: water (51) | integrado (visto no Studio em 2026-12-16) |
| A01_05_CerealBox | A01 | Decoração | prateleiras: soup_dry (41), snacks (63) | integrado (visto no Studio em 2026-12-16) |
| A01_06_CannedMeat | A01 | Decoração | prateleiras: canned (75) | integrado (visto no Studio em 2026-12-16) |
| A01_07_Bread | A01 | Decoração | prateleiras: soup_dry (41), bakery (1) | integrado (visto no Studio em 2026-12-16) |
| A01_08_FoodRation | A01 | Coletável | item `emergency_ration` (onde o item aparece no mundo + prévia no inventário); prateleiras: pharmacy (15) | integrado (visto no Studio em 2026-12-16) |
| A02_01_Chocolate | A02 | Coletável | item `chocolate_bar` (onde o item aparece no mundo + prévia no inventário); prateleiras: snacks (63), checkout (6) | integrado (visto no Studio em 2026-12-16) |
| A02_02_Coffee | A02 | Coletável | item `coffee_tin` (onde o item aparece no mundo + prévia no inventário); prateleiras: snacks (63) | integrado (visto no Studio em 2026-12-16) |
| A02_03_SodaCan | A02 | Decoração | prateleiras: beverages (73), checkout (6) | integrado (visto no Studio em 2026-12-16) |
| A02_04_CandyBag | A02 | Coletável | item `candy_pack` (onde o item aparece no mundo + prévia no inventário); prateleiras: snacks (63), checkout (6) | integrado (visto no Studio em 2026-12-16) |
| A02_05_TeddyBear | A02 | Decoração | prateleiras: household (72), personal (8) | integrado (visto no Studio em 2026-12-16) |
| A02_06_Book | A02 | Decoração | prateleiras: household (72), personal (8) | integrado (visto no Studio em 2026-12-16) |
| A02_07_PlayingCards | A02 | Decoração | prateleiras: household (72), checkout (6), personal (8); suporte a animação: Hinges | integrado (visto no Studio em 2026-12-16) |
| A02_08_CassetteTape | A02 | Decoração | prateleiras: household (72), personal (8) | integrado (visto no Studio em 2026-12-16) |
| A03_01_Toolbox | A03 | Coletável | item `toolbox` (onde o item aparece no mundo + prévia no inventário); prateleiras: hardware (25); suporte a animação: Hinges | integrado (visto no Studio em 2026-12-16) |
| A03_02_Hammer | A03 | Coletável | item `hammer` (onde o item aparece no mundo + prévia no inventário); prateleiras: hardware (25) | integrado (visto no Studio em 2026-12-16) |
| A03_03_Screwdriver | A03 | Decoração | prateleiras: hardware (25) | integrado (visto no Studio em 2026-12-16) |
| A03_04_Wrench | A03 | Decoração | prateleiras: hardware (25) | integrado (visto no Studio em 2026-12-16) |
| A03_05_Crowbar | A03 | Decoração | prateleiras: hardware (25) | integrado (visto no Studio em 2026-12-16) |
| A03_06_WoodenPlank | A03 | Coletável | item `wood_planks` (onde o item aparece no mundo + prévia no inventário) | integrado (visto no Studio em 2026-12-16) |
| A03_07_NailsBox | A03 | Coletável | item `nails_box` (onde o item aparece no mundo + prévia no inventário); prateleiras: hardware (25); suporte a animação: Hinges | integrado (visto no Studio em 2026-12-16) |
| A03_08_DuctTape | A03 | Decoração | prateleiras: hardware (25), household (72) | integrado (visto no Studio em 2026-12-16) |
| A03_09_MetalScrap | A03 | Coletável | item `metal_scrap` (onde o item aparece no mundo + prévia no inventário) | integrado (visto no Studio em 2026-12-16) |
| A03_10_Rope | A03 | Decoração | prateleiras: hardware (25), household (72) | integrado (visto no Studio em 2026-12-16) |
| A04_01_BasicBackpack | A04 | Equipamento | prateleiras: equipment (8) | integrado (visto no Studio em 2026-12-16) |
| A04_02_AdvancedBackpack | A04 | Equipamento | prateleiras: equipment (8) | integrado (visto no Studio em 2026-12-16) |
| A04_03_Flashlight | A04 | Decoração | prateleiras: household (72) | integrado (visto no Studio em 2026-12-16) |
| A04_04_Lantern | A04 | Equipamento | prateleiras: equipment (8); suporte a animação: Hinges | integrado (visto no Studio em 2026-12-16) |
| A04_05_FirstAidKit | A04 | Decoração | prateleiras: pharmacy (15); suporte a animação: Hinges | integrado (visto no Studio em 2026-12-16) |
| A04_06_Battery | A04 | Decoração | prateleiras: household (72), pharmacy (15) | integrado (visto no Studio em 2026-12-16) |
| A04_07_WalkieTalkie | A04 | Decoração | prateleiras: household (72), equipment (8) | integrado (visto no Studio em 2026-12-16) |
| A04_08_SleepingBag | A04 | Equipamento | prateleiras: equipment (8) | integrado (visto no Studio em 2026-12-16) |
| A04_09_TravelerPack | A04 | Equipamento | prateleiras: equipment (8) | integrado (visto no Studio em 2026-12-16) |
| A04_10_MilitaryBackpack | A04 | Equipamento | prateleiras: equipment (8) | integrado (visto no Studio em 2026-12-16) |
| A04_11_GoldenBackpack | A04 | Equipamento | prateleiras: equipment (8) | integrado (visto no Studio em 2026-12-16) |
| A05_01_Sofa | A05 | Móvel | `prop_furniture_couch` (1 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A05_02_DiningTable | A05 | Móvel | `prop_furniture_dining_table` (2 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A05_03_WoodenChair | A05 | Móvel | `prop_furniture_chair` (11 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A05_04_SingleBed | A05 | Móvel | `prop_furniture_bed` (3 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A05_05_Bookshelf | A05 | Móvel | `prop_furniture_bookshelf` (1 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A05_06_KitchenCabinet | A05 | Móvel | `prop_furniture_kitchen_counter` (2 no mapa); `prop_shelter_food_cabinet` (1 no mapa); suporte a animação: Hinges | integrado (visto no Studio em 2026-12-16) |
| A05_07_Refrigerator | A05 | Móvel | `prop_shelter_refrigerator` (1 no mapa); suporte a animação: Hinges | integrado (visto no Studio em 2026-12-16) |
| A05_08_Wardrobe | A05 | Móvel | `prop_furniture_wardrobe` (1 no mapa); suporte a animação: Hinges | integrado (visto no Studio em 2026-12-16) |
| A05_09_CoffeeTable | A05 | Móvel | `prop_furniture_coffee_table` (1 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A05_10_FloorLamp | A05 | Móvel | `prop_furniture_floor_lamp` (1 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A06_01_CRTTelevision | A06 | Eletrônico | `prop_electronics_crt_tv` (1 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A06_02_AnalogRadio | A06 | Eletrônico | `prop_electronics_radio` (1 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A06_03_VHSPlayer | A06 | Eletrônico | `prop_electronics_vhs_player` (1 no mapa); suporte a animação: Vcr | integrado (visto no Studio em 2026-12-16) |
| A06_04_VHSTape | A06 | Decoração | prateleiras: household (72), personal (8) | integrado (visto no Studio em 2026-12-16) |
| A06_05_LandlineTelephone | A06 | Eletrônico | `prop_electronics_telephone` (1 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A06_06_WallClock | A06 | Eletrônico | `prop_electronics_wall_clock` (1 no mapa); suporte a animação: Clock | integrado (visto no Studio em 2026-12-16) |
| A06_07_SecurityCamera | A06 | Eletrônico | `prop_electronics_security_camera` (2 no mapa) | integrado (visto no Studio em 2026-12-16) |
| A06_08_EmergencySpeaker | A06 | Eletrônico | `prop_electronics_emergency_speaker` (1 no mapa) | integrado (visto no Studio em 2026-12-16) |

Itens do jogo sem modelo do dono (continuam com o placeholder): `baseball_bat`, `kitchen_knife`, `seed_packet`, `fresh_vegetables`, `collected_water`.
