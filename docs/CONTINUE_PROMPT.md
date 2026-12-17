# Prompt para continuar numa nova sessão do Claude

Cole o texto abaixo na nova conversa (Claude Code, aberto na pasta do projeto).

---

Continue o trabalho visual do meu jogo de Roblox neste repositório (Juann027/JustAnotherAIRobloxGame). Responda em português.

Antes de qualquer coisa, leia nesta ordem:
1. `AGENTS.md`: regras do projeto. Você (Claude) cuida do visual, do mapa e da integração de assets.
2. `docs/STATUS.md`: o milestone atual (0.7.4b) e a seção "Handoff (how this work is run)", com ferramentas, comandos e o ciclo de teste no Studio.
3. `docs/assets/NEXT_ASSETS.md`: a lista medida dos próximos modelos 3D (A07–A10) e das texturas, com os prompts.
4. `docs/ASSET_IMPORT.md`: como importar modelos e texturas.
5. Em `docs/knowledge/HOME.md`, a linha "Visuals, props, map art, assets".

Onde parou:
- A branch `phase/0.7.4b-texture-pilot` (PR #13, rascunho) fica sobre a `phase/0.7.4a-asset-infrastructure` (PR #12, rascunho).
- O piloto de texturas da sala está pronto e aprovado: papel de parede, piso, madeira pintada, aviso, mancha no teto e a TV virada para a sala com a transmissão. Eu recusei os X de fita na janela, e eles foram removidos.
- Próximo passo: aplicar as 11 texturas que eu já gerei (lista "Já geradas" em NEXT_ASSETS) em outros cômodos e no supermercado. Depois, as texturas novas e os modelos A07+ quando eu mandar.

Regras que não mudam:
- Peça meu OK antes de qualquer envio de asset para a minha conta.
- Imagens: eu importo pelo Asset Manager → Importar e você usa os IDs que aparecem lá. Não use o envio de imagem do Assistant, porque essas imagens não aparecem como textura. Nunca invente IDs.
- Não faça merge, não mexa na `main`, não publique o jogo. Não altere economia nem crie mecânicas.
- Diga o que foi visto ao vivo no Studio e o que é só teste automatizado.
- Os originais das texturas ficam em `assets/source/textures/` (só no meu PC, fora do git). Os arquivos processados ficam em `assets/textures/<lote>/` (`tools/textures/process_textures.py`).

Comece confirmando o estado (`git status`, branch, testes) e me diga o plano para as 11 texturas antes de mexer.
