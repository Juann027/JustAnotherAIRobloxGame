# Horror Render Engine • protótipo visual 0.4

Base do PR #13, fb7b7fe. O objetivo artístico é separar calor externo, luz doméstica envelhecida, noite fria e fluorescência de mercado. Preservar a leitura de portas, alimentos, silhuetas e alertas vermelhos. As cores são propostas originais para o mapa do projeto. O protótipo usa efeitos nativos, sem shaders arbitrários ou ativos externos novos.

## Operação

Na branch prototype/hre-fixtures, execute `rojo serve default.project.json`, conecte uma cópia de testes no Studio e inicie Play. Prefira uma sessão solo no abrigo, fora de menus. A HRE inicia ativa no Studio e desligada fora dele. O mapa, horários, remotes, economia, materiais e regras de partida continuam sob controle do projeto.

| Tecla no Studio | Resultado |
|---|---|
| J | Entra ou sai da sala de estar existente, com câmera fixa. Inicia em B. Uma câmera Scriptable já ocupada impede a entrada. |
| K | Alterna A (jogo original) e B (HRE) na sala ou na visão normal. |
| L | Na sala, alterna Interior, Day, Night Supermarket, Kitchen, Basement, Bedroom e Garage. |
| P | Alterna Low, Medium, High e Ultra. |

O Output mostra perfil, A/B e qualidade. O laboratório congela a oscilação da lâmpada e aplica o perfil imediatamente. O personagem continua onde estava e a partida continua correndo. Evite movimento ou interações durante a captura. J restaura a vista. A remoção do personagem encerra o laboratório. Se o mapa remoto estiver descarregado por streaming, faça o ensaio já no abrigo.

## Luminárias 0.4

Durante Play, permaneça fora da câmera J. Use U para comparar apenas a luz adicional e K para comparar toda a HRE. O atributo local HREAccents começa ligado. P alterna o limite de 1, 2, 3 ou 4 luzes auxiliares em Low, Medium, High e Ultra. O laboratório J usa uma luz de referência independente, com sombra só em Ultra.

- A cada meio segundo, o cliente atualiza a lista na pasta Lighting de AuthoredMap.Supermarket ou AuthoredMap.Shelter. Só entram FluorescentTube com SurfaceLight e BatteryLantern_ com PointLight dos respectivos grupos e com BaseBrightness. As fontes originais permanecem sob controle do servidor.
- A distância máxima é 34 studs no mercado e 19 no abrigo. Neste último há limite vertical de 7 studs. Uma fonte em uso ganha preferência de 1,5 stud para reduzir trocas. A posição é a do personagem. Na falta de fonte elegível não há reforço.
- HREAccent tem a cor e o alcance da fonte, sem sombras. Brilho alvo limitado a 35% do original e à intensidade de perfil, com atenuação por distância. A entrada é gradual. A saída ao perder seleção é imediata para respeitar o limite. Redução de movimento fixa a potência e remove a interpolação local.
- A oscilação afeta somente o reforço das lanternas e dos tubos marcados Flicker. Não há simulação de apagões, consumo de energia ou desgaste.
- Teste entre gôndolas no Dia 0, junto à lanterna da sala à noite e entre andares. Confira paredes finas e trocas de seleção. A cada meio segundo, junto com a lista, um raycast da luminária até a cabeça ou o tronco do personagem descarta as fontes atrás de paredes (peças com transparência 0,95 ou mais não bloqueiam; luminárias além de 36 studs não são testadas). No Explorer do cliente verifique ausência de HREAccent em EXIT, tubos mortos e alertas. Ao pressionar U ou K para desligar, nenhum HREAccent deve ficar ativo.

## Teste rápido da versão 0.3

Entre na sala com J. Use P até High, depois M para animar a imagem. Compare N ligado e desligado sobre uma parede clara. Use G e espere até 12 segundos para observar a faixa suave de interferência. K desativa toda a camada. Saia com J. Confira as mensagens no Output, inclusive se houver falha ao criar a textura.

| Tecla Studio | Atributo local | Padrão |
|---|---|---|
| M | Movimento analógico apenas na câmera de laboratório | Congelado ao entrar |
| N | HREGrain | Ligado a partir de Medium |
| G | HRETracking | Desligado, disponível em High e Ultra |
| Y | HRELines | Ligado em High e Ultra |
| V | HREVignette | Ligado |

Os atributos são booleanos no LocalPlayer. O limite da qualidade prevalece. O modo de movimento reduzido desliga granulação e interferência inclusive no laboratório. As linhas e vinheta permanecem estáticas. O editor 0.2 continua compatível com os nove canais, sem esses interruptores.

Uma única imagem local de 128 × 128 recebe 64 KiB de pixels RGBA na criação. O script desloca o mosaico em até 6, 9 ou 12 passos por segundo conforme a qualidade. Trata-se de uma aproximação com padrão repetido. Se a alocação, escrita ou vinculação falhar, a camada libera os recursos, avisa uma vez e abandona a granulação até reiniciar o script. Nenhuma alteração de permissão é feita. A faixa escura opcional varre a tela em dois segundos a cada doze segundos de tempo ativo. Não há flashes ou alteração da geometria da imagem.

Confira em dispositivo real se o mosaico aparece, se o movimento incomoda e se as teclas conflitam com outro controle. Compare texturas e HUD sobre fundo claro e escuro. Em Low não deve haver alocação da imagem. Em A não deve restar granulação.

## Contrato de integração

- O HUD publica apenas a fase do StateSync no atributo local HREPhase. Uma única assinatura atende aos dois sistemas. O cliente não envia informações ao servidor.
- HREProfiles lê Config.Shelter.Rooms e World.ShelterOrigin, como WorldBuilder. Usa a posição do HumanoidRootPart nas caixas dos quartos, sem Garden e WaterCollector. Em interseções vence a maior distância horizontal à face mais próxima, com desempate pela ordem da configuração. Corredores sem caixa usam o exterior.
- HorrorRender cria ColorCorrectionEffect e BloomEffect locais em Lighting. As correções se acumulam com as do GameManager. Cada canal converge em cerca de 0,75 s até 95% do destino. O relógio, a atmosfera e os efeitos originais permanecem ativos em A e B. Não há alteração de ClockTime para simular a noite.
- O laboratório mantém uma luz fixa de referência. Na partida, as luzes auxiliares ficam nas luminárias do mapa.
- A vinheta usa quatro gradientes. Linhas horizontais estáticas simulam vídeo analógico em High e Ultra. Sem distorção UV ou LUT. A camada fica atrás do HUD.
- HREEnabled (booleano), HREQuality (string) e HREReducedMotion (booleano) são atributos locais de Players.LocalPlayer. Exemplo no cliente para ativar em teste privado fora do Studio.

```lua
local player = game:GetService("Players").LocalPlayer
player:SetAttribute("HREQuality", "High")
player:SetAttribute("HREReducedMotion", true)
player:SetAttribute("HREEnabled", true)
```

Redução de movimento do Dossier ou do atributo elimina a oscilação e a interpolação. As preferências duram a sessão. Sem menu adicional ou persistência. Para desativar, saia do laboratório e defina HREEnabled como false.

## Volumes 0.2

A caixa de cada cômodo vem do Config. Nos dois studs internos junto às paredes verticais, a distância horizontal d produz u = clamp(d/2, 0, 1) e peso u²(3−2u). Aplique esse peso aos nove canais entre exterior e cômodo. A luz auxiliar é limitada pelo alvo espacial para desaparecer na borda. O eixo Y só seleciona o andar. O efeito de borda também ocorre junto a paredes sem portas. Não há interpolação direta entre quartos contíguos.

Kitchen, Garage, MainBedroom/Bedroom e todo o basement usam perfis próprios. Interior é o padrão dos demais cômodos. A tabela abaixo resume a base original. J e L permitem prévia com peso integral. O editor portátil HRE Studio exporta a atribuição H.profiles para substituir somente esse trecho de src/shared/HREProfiles.luau. Sua prévia é ilustrativa.

## Direção de cor

| Seleção automática em ordem | Perfil | RGB multiplicativo | Objetivo visual |
|---|---|---|---|
| Sem fase ou MatchEnd | Desligado | — | Preservar apresentação original |
| DayZero | Supermarket | 223 244 215 | Branco fluorescente puxando para verde, mantendo rótulos legíveis |
| Dentro do abrigo | Interior | 255 241 202 | Lâmpada âmbar sobre madeira e papel manchado |
| Night no exterior | Night | 202 226 239 | Sombras frias com leve elevação dos escuros |
| Demais estados externos | Day | 255 237 207 | Sol de tom palha, contraste moderado |

A noite no interior conserva o perfil do cômodo sobre a iluminação noturna do servidor. Ajuste os valores em src/shared/HREProfiles.luau.

| Qualidade | Limite de atualizações/s | Bloom adicional | Linhas | Sombra no laboratório |
|---|---:|---|---:|---|
| Low (toque) | 10 | não | 0 | não |
| Medium (demais) | 15 | sim | 0 | não |
| High | 24 | sim | 80 | não |
| Ultra | 30 | sim | 120 | sim |

Os limites regulam o script, sem fixar FPS ou qualidade do motor.

## Critérios de aceitação no Studio

1. Capture A e B com J e K, mesma fase estável, resolução e qualidade. Aguarde o fim da transição do servidor. Compare janela, aviso na parede, textura do piso e detalhes na sombra. Repita L e K em cada perfil. O ensaio mede somente o acréscimo da HRE.
2. Na visão normal teste o mercado no Dia 0, a entrada e saída da sala, transição para a noite e encerramento. Verifique avisos de ameaça, troca de luminária, degraus de brilho e contornos no HUD. Confira se não surgem erros no Output.
3. Alterne dez vezes, reinicie o personagem e conte os efeitos. Máximo de um HREGrade, um HREBloom e uma HRELocalFill por cliente. Em A nenhum deles deve permanecer na cena. Confira controles e câmera após sair.
4. Com dois clientes, alterne K em apenas um. Confirme que o outro mantém iluminação e fase. Teste redução de movimento e configurações em aparelho com toque.
5. Meça tempo de quadro mediano e p95 em 30 s por modo, após aquecimento, no mesmo hardware e trajeto. Registre dispositivo, qualidade Roblox, preset, fase e resolução. Se o custo prejudicar o aparelho alvo, reduza linhas e sombras antes de ajustar cores.

## Verificação reproduzível

```sh
lune run tests/hre.luau
lune run tests/hre_fixtures.luau
lune run tests/run_tests.luau
mkdir -p build
rojo build default.project.json -o build/hre.rbxl
```

A suíte HRE é independente da suíte geral. Testes locais com Lua compatível e serviços simulados não validam tipos Roblox, renderização, streaming ou desempenho. Ver STATUS para o registro de execução.
