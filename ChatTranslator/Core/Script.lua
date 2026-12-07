-- Chat-Translator - Core/Script.lua: script and language detection on raw UTF-8 bytes
-- (docs/SPEC-0.1.md section 4). Pure Lua 5.1: no WoW API, no globals besides ChatTranslator.
-- It lives in the core so it works before any language pack is loaded. C_Intl is only reported.

local CT = ChatTranslator
local Script = {}
CT.Script = Script

local Utf8 = CT.Utf8
local classAt = Utf8.ClassAt
local byte, find, gmatch, gsub, sub = string.byte, string.find, string.gmatch, string.gsub, string.sub

---------------------------------------------------------------------------------------------------
-- Latin-script stopword vote. Each list is the top of the OpenSubtitles 2018 frequency list of that
-- language (hermitdave/FrequencyWords, translator_research/data/freq_*_50k.txt) cut at 50 alphabetic
-- words, plus a few chat words; Italian has no frequency list on disk and is hand-written. German also
-- carries "auch hab kein keine mehr muss schon" (round 2: "hab keine zeit mehr, muss los" voted Spanish on
-- "los" alone).
-- A word on exactly one list scores 2 for that language; a word on several lists scores 1 for each.
-- Unique diacritics score 2 per occurrence. The best language wins when it leads the runner-up by at
-- least 1, otherwise the line counts as English. Measured on Tests/fixtures/detect_samples.tsv
-- (120 lines, 20 per language): see docs/MEASUREMENTS.md; no English line is ever classed foreign.
-- English also carries "per os" (trade chat: "per run", "MS>OS"): on Adam's English chat log (340 lines)
-- they alone sent 9 English lines to the Italian and Portuguese packs.
---------------------------------------------------------------------------------------------------

local LISTS = {
  en = "about all and anyone are at be but can do don for get go have he here him if in is it just know like "
    .. "looking me my need no not now of oh on one out right she so some that the there they this to up was we "
    .. "what will with you your per os",
  de = "aber an auf bin brauche brauchen da das dass dem den der dich die dir du ein eine einen er es für gruppe "
    .. "habe haben hast hat hier ich ihr in ist ja jemand mich mir mit nein nicht noch nur sich sie sind so suche "
    .. "und uns von war was wenn wie wir zu auch hab kein keine mehr muss schon dann "
    -- German chat as players type it, with and without accents: the commonest words of real German lines and of
    -- the pack's own chat tables, minus every word that English chat, the other Latin packs' dictionaries or the
    -- other lists here use (measured 29 Nov 2026 on lines not used to pick them: no English, Polish or Portuguese
    -- line changed)
    .. "suchen oder sucht aktuell kann immer nach euch zum damit leute einer heiler biete dds gerne hoch "
    .. "spielen spieler wird wurde gesucht einfach gern heute melden verstarkung verstärkung werden wieder "
    .. "würde eule gibts hexer meinem meinen meldet moin nette oben rekrutiert stamm uhr zusammen abend aktive "
    .. "allianz doch echt ganz geaddet kommt machen meine paar platz seit warum anfrage dafur dafür denn "
    .. "entspannte gerade gespielt gibt jetzt konnen können magier nochmal offen ohne schami soll suchst "
    .. "unseren viele weiterhin zur ambitionierte bist bock dabei direkt einem flugpunkt fragen gefunden "
    .. "gesehen hoffentlich hordler jager jäger klassen kommen letzte melde mitstreiter raiden raidgilde "
    .. "stammraid titel unsere verpasst viel vielleicht voll vor weiter willkommen woche aktuellen allein "
    .. "anbieten andere anderen anfanger anfänger anschluss anschreiben antwort aus beitrag bekommen benotigen "
    .. "benotigt benötigen benötigt brauch bringt bzw dank davon deine derzeit deutsche diesen durch ebenfalls "
    .. "einige einladen einmal erst ersten erzmagier etwas eure feierabend festen freuen gefahrlich gefährlich "
    .. "geht gehts gelesen gemacht genauso geschickt gluck glück habt hatte hilfe huhu inis katze keinen konnt "
    .. "könnt legen mochtest moglich musst möchtest möglich neu neue offspecc quatschen raidkader schamanen "
    .. "schau schieben schule sehr seid selbst sieht sollte sowas specc spiel steht stunden",
  fr = "a as au avec besoin bien ce cherche dans de des du elle en est et faire fait groupe il ils je la le les "
    .. "mais me merci moi mon ne non nous on oui pas plus pour que quelqu qui si suis te tout tu un une va vous y "
    .. "à ça était "
    -- French chat as players type it, with and without accents: the commonest words of real French lines and of
    -- the pack's own chat tables, minus every word that English chat, the other Latin packs' dictionaries or the
    -- other lists here use (measured 29 Nov 2026 on lines not used to pick them: no English, Polish or Portuguese
    -- line changed)
    .. "guilde recrute joueurs serveur jeu sont contre recrutement sombrefer tache tâche bonne tous cote "
    .. "entraide avoir contenu echange explosif francophone rejoins retour soirs toujours anciens bienvenus "
    .. "côté donjons finkle objectif rejoindre tete tête aventure dispo dès equi féral heaume humeur pretre "
    .. "recherchons recrutent rejoignez semaine sommes thandol viaduc amnennar apres après autres avancer "
    .. "bienvenues bâton chasseur communaute communauté coté cœur démo egalement familiale ouvre peux plaisir "
    .. "pourquoi priorite priorité profils serieuse sérieuse tenebres toutes trouver vend vieux votre également "
    .. "afin aucune aussi bienveillante cdo certains cette cherches collectionneurs compagnons conviviale créer "
    .. "cuir debutants decontractee decouvrir demoniste detendue dimanche discuter donjon débutants "
    .. "décontractée découvrir démoniste détendue fondee fondée fous francaise française hésite intéressés "
    .. "jette jeux joie jouer journee journée maintenant membres metiers midi montures métiers niveaux nodead "
    .. "nouveaux objet obligatoire pouvez prendre problème progresser préparation prêtre rangs recruter "
    .. "recrutons restes sacré ses solidaire sorties soudee soudée spe spé survie svp tourne voir voor voulais "
    .. "vétérans équi équipe abercrombie abonnements actifs activitees activitées actuelle admet agilite "
    .. "agilité aimeriez aimes ainsi aliance alors amelio ammennar amnemar amnenar amuser amélio ancien "
    .. "anciennement anneau anniversaire apero apprend apéro armure arrivants assez attendus aube aucun aujourd "
    .. "aurait auras autour avait avalonia avenir aveugle avons baguette basé",
  es = "a ahora al algo alguien aquí así bien bueno busco como con de del el en es eso esta esto estoy está favor "
    .. "grupo ha hay la las le lo los me mi muy más necesito no para pero por que qué se si su sí te todo tu un "
    .. "una vamos y ya yo "
    -- Spanish chat typed the way it is typed (manana, tambien, xq, porfa, tío, vosotros): the words of the pack's own
    -- chat tables and of real Spanish lines, with and without accents, minus every word that English chat, the other
    -- Latin packs' dictionaries or the other lists here use (measured 29 Nov 2026: invented Spanish chat went from
    -- 84 to 95 per cent read as Spanish, real Spanish lines from 57 to 87; no English, German, French, Italian,
    -- Polish or Portuguese line changed)
    .. "hermandad alianza voy cómo española espanola hacer dónde donde hace algún algun clases jugadores fue "
    .. "cuánto cuanto jugar quién quien puedes también tambien chamán mejor noche puede mazmorras reclutamiento "
    .. "montura tiempo buen clase hago paladín mazmorra precio unirme cuenta ganas brujo cazador mañana manana "
    .. "nuevo puedo tienes maná porfa reclutamos vuelvo activa ayuda faltan farmear llego pícaro picaro español "
    .. "espanol mision mí otras alguna comunidad contenido gustaría gustaria misión susurro correo esperad "
    .. "hecho hispana hoy juego otra subasta suerte tierras tú vaya alguno días encuentro farmeando fuego haces "
    .. "llevo luego mismo piedra tocó activos daño están estan jueves pueden quiero reforzar sirve todavía "
    .. "viernes ahí asi buena bufo buscador cualquier farmeo hice interesa nosotros quieres apunta ayudar cae "
    .. "compañero companero crear cuando cuántos cuantos día españa espana esperen hablo hacemos hueco listos "
    .. "nocturna nueva ojo profesiones raideo sanador sueño sueno allá años cayó cayo enfocada estáis listo "
    .. "martes mineria misiones muerte muerto necesitamos nuestro paño poción pocion propina pullea raidear "
    .. "razón razon siempre verdad broma compañeros companeros conecto cuero cuesta dejo estaba flipa fuera "
    .. "gremio jajaja levelear llegar mierda pides primera prisa progresión progresion subiendo tenéis teneis "
    .. "tienen trabajo cenar conmigo cosas coña craftear cuál cual decir despues después dices echaron "
    .. "emisarios empezamos equipo esperadme ganar grax habla hablamos hablar hablas hambre hiciste irme juega "
    .. "masacre mejora mensaje miércoles miercoles mía narices necesidad necesitas olvidar pasada pasar pasas "
    .. "pasé pase perdón perdon personaje pide progreso pulleo quedan quiere receta siento toalla veo vuelta "
    .. "actividad adelante agregar agujas ahorita antemano apestadas apuntas asesinato aun ayer bestias "
    .. "bienvenidos botín botin buscáis buscais cagado calavera chido cierto compartes corriendo cuevas "
    .. "demonología dicen duele echas empezar envío escríbeme escribeme estaría estepas fijo frío guarida guay "
    .. "hemos hispania interesada interesado invitación invitacion jugando levear llave llega lleno lvlear "
    .. "materiales mejores mixta muero tío xq nadie vosotros vosotras ustedes joder hostia ostia vuestro "
    .. "vuestra cabron cabrón jeje porfavor ninguno ningun ningún muchos tampoco allí tenemos hacéis haceis "
    .. "podéis molaria flipas flipo currar curro tía chaval chavales peña vuelo hielo usad sois",
  it = "adesso al anche ancora bene cerco che chi ci ciao come con cosa del della di domani dopo dove fare fatto "
    .. "gli grazie gruppo hai ho il io lo ma mio molto non oggi per perché poi qualcuno questo qui se sei serve si "
    .. "sono sta sto sì ti tu tuo un una va "
    -- Italian chat as players type it, with and without accents: the commonest words of real Italian lines and of
    -- the pack's own chat tables, minus every word that English chat, the other Latin packs' dictionaries or the
    -- other lists here use (measured 29 Nov 2026 on lines not used to pick them: no English, Polish or Portuguese
    -- line changed)
    .. "orda livello cerchiamo piu siamo più alleanza livellare vuoi gioco lunedi mercoledi mercoledì chiavi "
    .. "espansione facciamo lunedì nella qualche altro appena giorni giovedi giovedì insieme nuovo orari "
    .. "particolare pozzo qualsiasi quindi sarebbe titolo voi vorrei abbiamo aggiornamento aiutare altre amici "
    .. "arrivare assegnazione attiva attivi attuale classiche contenuti degli diventare entrambe esclusivamente "
    .. "esiste esperienza essere eternita gioca giocatori già istance istanza meglio molta molti nuova ogni "
    .. "oltre ovviamente perchè personaggi però pezzi piacerebbe popolato popolazione possibile possono puoi "
    .. "pushare qualcosa quant quella ragazzi secondo senza vado valutiamo vostra abbandonato abbia accesso "
    .. "activision aggiornare aggiungere aiutarci alleate alleato allora allucinante almeno altri amicizia "
    .. "andare andati andro andrò annunci anzi approfondire aprictaedthanks arricchira arricchirà aspetta "
    .. "aspetto aspettà assieme assolutamente attenzione attive attivo attualmente avete avversari azzurre "
    .. "basso bastano benvenuto bilanciata bilanciato blacklist bloccati borsa bottone bullonaccio buona "
    .. "buongiorno cambiamento capire caratteristiche cattiva cercare cercate chiama chiaramente chiarimento "
    .. "chiave chiedo chiunque cimenteremo ciò classi cmq cobrakai competitivi completati comprano comunque "
    .. "concludere congreghe conoscere consegni consumabili contattato contatto cose cosi costare così creato "
    .. "creazione crescere dalla danno dedizione definiti desideri differenza dipende diritto dirti discussioni "
    .. "disponibili divertirci divertirsi divisi dragonfang dreadnaught droppano druido ehi eliminare entrambi "
    .. "entrano entrate erbalismo esci espansioni esplorare eternità expare expati",
  pt = "a agora alguém aqui as bem com como da de do e ela ele em então estou está eu foi grupo isso mais mas me "
    .. "meu minha muito na no não o obrigado os para pode por preciso procuro que se ser seu sim sua só tem tudo "
    .. "um uma vai vamos você vou é "
    -- Brazilian chat typed the way it is typed (vlw, tô, kkkk, alguem, tambem): the words of the pack's own chat
    -- tables and of real Portuguese lines, with and without accents, minus every word that English chat, the other
    -- Latin packs' dictionaries or the other lists here use (measured 29 Nov 2026: invented Brazilian chat went from
    -- 66 to 94 per cent read as Portuguese, real Portuguese lines from 86 to 97; no English, German, Spanish, French,
    -- Italian or Polish line changed)
    .. "alguem fazer mesmo jogar ainda já quem jogo dá tenho alguma lá tô faço faco jogadores noite aí quero "
    .. "também tambem chama upar ajuda pessoal acho deu vcs algum coisa qualquer caiu ajudar melhor assim nossa "
    .. "recrutando ao novo demais guildas ideia kkkkk seja vocês fazendo fiz valeu vlw daqui quiser tiver amanhã "
    .. "amanha ativa conteúdo conteudo entao fim hoje mensagem olho dizer mim nível oq personagem comigo depois "
    .. "farmar montaria ouro pedra raidar vem achar desculpa facção faccao ficou fiquei horário jogando manhã "
    .. "manha pouco recruta ruim temos há masmorra olá sair saudades chegar começar comecar deixa errado ficar "
    .. "membros mesma morreu nesse vejo vindo vontade além alem comecei eles essas estão estao falou nenhum "
    .. "outra saudade tava trabalho umas voltar achei bruxo chamar disso dúvida duvida dúvidas duvidas gostei "
    .. "história hj indo kkkk masmorras msm obrigada ontem outros saiu sinto sozinho upando acham alguns ativos "
    .. "boas brincando caçador cacador começando comecando convidar erro fogo ganhar gosto guerreiro ladino "
    .. "levar meia mto ninguém ninguem nosso preço preco quase queira raiva recrutamento tankar trocar venha "
    .. "várias vão vao às acabei achando afim blz brasileira clássico começa comeca comunidade criei escarlate "
    .. "feira fiquem galho interessados mandei mandou missão missao muitas novos nós olha outro pfv pontos "
    .. "precisando recrutar ressa tenha tinha tive vinda viu voltada acabou adicionar adiciono aos aprendendo "
    .. "atenção atencao ativo brabo bônus cadê chego conhecer covil expansão expansao facções faccoes faça faca "
    .. "fechou fixo kkkkkk lixo maior meus morrendo morri olhada poderia quebra querendo regra sdds teria tão "
    .. "verdade vergonha voltado voo xamã xama zoando ótimo otimo abertas aberto aconteceu agr aniversário "
    .. "antigas apanhar aproveitar chegou clicar coisas consegue conseguindo conseguiu convida curiosidade "
    .. "deixar demorando eae eita encher enquanto esses estava estiver falei fazem gládio gladio haja interessar "
    .. "itens melhores mico missões missoes nerfado obg parei pessoas pra nao tamo bora relaxa partiu rsrs vezes "
    .. "quantas seus esqueci travou ixi puxa puxando gorjeta rapidinho espalha disponível disponivel inscrevam "
    .. "bebendo peito nenhuma voce tbm faltando reservado procurando",
  -- Polish: the top of freq_pl_50k without the one-letter words and "to", "go", "ty", which English chat
  -- types too ("i think", "go go", "ty all"); plus the chat words of the LFG and guild lines.
  pl = "nie się na że co jest tak jak ale mnie mi za ja tym tego ci po tylko czy tu może jestem ma cię mam "
    .. "jesteś już jeśli dla wiem coś dobrze więc od teraz wszystko być będzie masz nic szukam szukamy ktoś "
    .. "dzięki siema gildia gildii grupy jeszcze "
    -- Polish typed without its own letters (ktos, moze, juz, dzieki): the commonest words of freq_pl_50k with
    -- the letters made plain, minus every word that English chat, the other packs' dictionaries or the other
    -- lists here use (measured 29 Nov 2026: such lines went from 38 to 64 per cent read as Polish, no English,
    -- German, Spanish, French, Italian or Portuguese line changed). "sie" (się) is German too: both get one point
    -- for it (30 more stripped Polish lines read as Polish, no German line changed)
    .. "moze cie jestes juz jesli wiec byc bedzie prosze jej gdzie kiedy ciebie sobie byl wiesz bardzo bylo "
    .. "przez jego chce dlaczego pani moj zeby chcesz tez tutaj naprawde nigdy kto mozesz przepraszam gdy musze "
    .. "porzadku dziekuje nawet chyba domu ona prawda zrobic byla wlasnie bede zawsze musisz dzieki bez tej "
    .. "troche ktos panie jestesmy powiedziec ktory czas twoj musimy lat mozemy wszyscy toba prostu chodzi "
    .. "razem stalo czesc mna czego mysle przed boze raz czemu bedziesz niz ludzie dalej czym dobry przy ludzi "
    .. "dzien zycie lepiej mial rzeczy twoja czasu temu robisz myslisz niech ktore oczywiscie siebie powiedzial "
    .. "daj moim chodz nikt twoje tych dlatego pewnie powiedz aby wtedy wyglada mojego mowi dzis taki miec jako "
    .. "dwa potem takie wszystkie znaczy rozumiem dzieje bedziemy wiele stad oni mojej miejsce isc kilka pomoc "
    .. "duzo jasne bylem swoje mysli caly skad wiedziec dzieci ktora wam przykro mozna jakies wszystkich nad "
    .. "jakis sposob trzeba niej pracy kogos tyle robic bardziej mowisz zanim zbyt szybko dzisiaj tobie takiego "
    .. "swietnie zobaczyc zaraz pewno mialem kocham mowie nadal jaki racje kochanie myslalem trzy ojciec robi "
    .. "stanie pozniej poniewaz idz zycia twoim przestan swoja chcialem dlugo mamo kiedys wciaz nadzieje beda "
    .. "jutro kazdy dni widze mogl stary taka zebys widzisz twojej potrzebuje znowu dziecko nocy znalezc sama "
    .. "dokladnie dnia pierwszy czuje pieniadze powiem zrobil miala gdyby nasz nasze razie samo byly sluchaj "
    .. "koniec chcial widzialem jakie wszystkim znam wczesniej spokoj chwile soba zostac zostal czegos zyje "
    .. "mowic bym ktorzy porozmawiac spojrz roku moga chcialbym zabic poza imie twojego lub kogo minut jakby "
    .. "prawie drzwi bylam jestescie posluchaj powiedzialem powodu powinnismy gdzies koncu sprawy czekaj pomysl "
    .. "zrobie wiemy wydaje byles razy moich czlowiek jednak innego dosc pomocy przeciez panu bron zadnych noc "
    .. "macie ciagle zebym zle powiedziala mowilem ktorego podoba miejscu jezeli skoro ojca powinienes sprawa "
    .. "niczego sie",
  -- Danish, Norwegian and Swedish: no pack reads them, so a line that votes "nordic" is left as it is (it was
  -- read as German on "er", "der", "du"). Only words English and the other six do not type on their own.
  nordic = "jeg ikke det og er der du har mange meget noget nogen hvad hvis skal vil kun lige også være på "
    .. "hej tak jag inte och är",
}
Script.LATIN_LANGS = { "en", "de", "fr", "es", "it", "pl", "pt" }

local STOP = {}            -- word -> array of language codes
for lang, list in pairs(LISTS) do
  for w in gmatch(list, "[^ ]+") do      -- never %S on UTF-8: see docs/SPEC-0.1.md 3.3
    local t = STOP[w]
    if not t then t = {}; STOP[w] = t end
    t[#t + 1] = lang
  end
end

local DIAC = {             -- lowercase letter that only one of the six uses often -> language (scores 2)
  ["\195\159"] = "de", ["\195\164"] = "de", ["\195\182"] = "de", ["\195\188"] = "de",   -- ß ä ö ü
  ["\195\162"] = "fr", ["\195\174"] = "fr", ["\195\187"] = "fr", ["\195\171"] = "fr",   -- â î û ë
  ["\195\175"] = "fr", ["\197\147"] = "fr",                                             -- ï œ
  ["\195\177"] = "es", ["\194\191"] = "es", ["\194\161"] = "es",                        -- ñ ¿ ¡
  ["\195\163"] = "pt", ["\195\181"] = "pt",                                             -- ã õ
  ["\195\178"] = "it", ["\195\172"] = "it",                                             -- ò ì
  ["\196\133"] = "pl", ["\196\153"] = "pl", ["\197\130"] = "pl", ["\197\155"] = "pl",   -- ą ę ł ś
  ["\197\186"] = "pl", ["\197\188"] = "pl", ["\196\135"] = "pl", ["\197\132"] = "pl",   -- ź ż ć ń
  ["\195\165"] = "nordic", ["\195\166"] = "nordic", ["\195\184"] = "nordic",            -- å æ ø
}

local scores = {}          -- reused between calls (no per-call allocation)
local diacs = {}           -- language -> letters of its own (DIAC) in the line, reused the same way

-- Vote(lowered) -> language code ("en" when nothing wins clearly), scores table (reused; copy it to keep).
local function latinVote(lowered)
  for k in pairs(scores) do scores[k] = nil end
  for k in pairs(diacs) do diacs[k] = nil end
  for w in gmatch(lowered, "[a-z\128-\255]+") do            -- apostrophes split: c'est -> c, est
    local langs = STOP[w]
    if langs then
      -- a word the Nordic class shares ("er", "der", "du") still counts in full for the other language, as it
      -- did before that class came; the Nordic class itself gets 1 for it
      local n, nordic = #langs, false
      for i = 1, #langs do if langs[i] == "nordic" then nordic = true end end
      local others = nordic and n - 1 or n
      for i = 1, #langs do
        local l = langs[i]
        local add
        if l == "nordic" then add = (n == 1) and 2 or 1 else add = (others == 1) and 2 or 1 end
        scores[l] = (scores[l] or 0) + add
      end
    end
  end
  gsub(lowered, "[\194-\197][\128-\191]", function(c)
    local lang = DIAC[c]
    if lang then
      scores[lang] = (scores[lang] or 0) + 2
      diacs[lang] = (diacs[lang] or 0) + 1
    end
  end)
  local best, bestScore, second = nil, 0, 0
  for lang, score in pairs(scores) do
    if score > bestScore then
      best, second, bestScore = lang, bestScore, score
    elseif score > second then
      second = score
    end
  end
  if best and bestScore - second >= 1 then return best, scores end
  -- a tie between English and one other language: English never writes that language's own letters
  -- ("heal dd hügel dann go can port": can, go against ü, dann), so a letter of its own decides
  if best and bestScore > 0 then
    local tied, other = 0, nil
    for lang, score in pairs(scores) do
      if score == bestScore then
        tied = tied + 1
        if lang ~= "en" then other = lang end
      end
    end
    if tied == 2 and scores.en == bestScore and other and diacs[other] then return other, scores end
  end
  return "en", scores
end
Script.Vote = latinVote

---------------------------------------------------------------------------------------------------
-- Simplified vs traditional Chinese. The 800 most frequent characters that occur only in CC-CEDICT's
-- simplified headwords (frequency from freq_zh_cn_50k) and, for each, its commonest traditional partner that
-- occurs only in traditional headwords, plus the WoW words of round 1. Measured on the corpora for an English
-- reader: 100 characters sent 38 of 199 traditional lines to the simplified pack; 800 send 2 (zhCN: 200/200
-- both ways). About 4.8 KB. CC-CEDICT (MDBG) is CC BY-SA 4.0; this is a list of characters, see LICENSES.md.
---------------------------------------------------------------------------------------------------

local SIMPLIFIED = "们这个来会吗没说为对还过样时开现给点让谢别话见儿妈发当该经爱觉问间诉谁错进欢国关"
  .. "无车尔应电认长帮动请实机杀亲东带种头学两许钱体将马记题边结办刚总变场难气谈计处备"
  .. "门员试证罗战乐队与远须师约号报够医兴枪决伤声识军亚内运贝宝选达击飞买单兰担护续条"
  .. "论绝张继丽疯写简坏紧钟装尽维强视议况静联险业务数礼烦随统轻转赛调却恶讲线复类书传"
  .. "莱风岁终脑连闭梦组伦赶弹满参费节戏饭争图监区责玛语极块药讨奥术权卖团导凯楼标义领"
  .. "换华顾热断纳惊赢产脸录仅独灵卫乱负释观狱怀资历顿乔则丝择习麦显画诺检设鱼骗级脱码"
  .. "滚俩毁弃虽练验厌爷萨严预职园坚剧专纪吓误闻规馆称丢谎虑举脚围临养寻读红遗谋鲁冲获"
  .. "败顺扰苏众响际态烟迟测细货脏鸡劳压谅户拥创胜辆属译敌温状烧尝盖镇汤汉顶阳质赌杂毕"
  .. "网摄树荣较签纽聪输恋银锁营迈龙摆抢软镜笔训废伟项怜厉诞艺岛饿课审欧协词贵谓猫轮奖"
  .. "纸疗辈织灭环鸟挥妇隐优库忆异厅执挂犹灯势烂猎铁黄绑蓝钥厨归访闹诚骑旧残赚档层猪盘"
  .. "袭裤阴驾净启绍陆奋财补鲜饼赞劲触墙伪胁闪编党罚舰庆乡潜帅络暂赏讯鲍损祷颗摇扫惧惯"
  .. "农宾评胆竞销宫阵惨兽夺纯构额邮帐呐卢载彻订违抛罢虚挡赖稳频盗献驶减针稣绪兹键嘘碍"
  .. "钻诗纹剑账圆乌厕哟洁颜贱逊韦阶辞阁牺绿侦卧丧滩贴凭荡娅济仪辩购撑誉酱亿饮邻骄轴宽"
  .. "桥闲唤绕惩缘诱耻瞒闯晓灾贾婴渐窃啰倾铃绳讶骚辑夹缩挣链孙积钢矶径祸肤壮偿艰韩舱驱"
  .. "贺骂剂饰龄贼泽牵仓币愤喷蛮冻穷隶励齐遥轨讽晕湿脉陈缝恼钩亏诅赐抚忧矿汇钮债栋侠凉"
  .. "贩诊递缠赋胶肠萝坠谍捡诸逻齿弥毙睁狮泪琼尘侧鹰挤纵鲸弯赔侣缓衬宠拦轰详溃尴询诶丛"
  .. "篮闷税妆饶页悬叹贷湾肮劝龟瘾绩扩谬槟扬纠钉册镑谜储钓谱赎炉肃窝荐润沟栏搅缉垒懒雾"
  .. "鲨谨谊呜筹铺笼鹅壳诈贫鉴坟腾伞坞饱诡堕贪锋辉横苍饥删浑拨谣绅庞蜡喽虾贡咙悦扑阅鸦"
  .. "诀榄剥铐烛绘刘烫邓窥携捣赣莲袜呗勋炼浓鸭跃婶呕础辅厢寿娱庙盐镖垫摊览厦颠综桩驴坛"
  .. "馅驻柠凑锅岗顽嘱拟饵宪羡浅茎纷搁蚁樱挚橱岿浆疭鸣聋冈讼绞晋鳄飘肿忏洒肾贿纱刹岂厩"
local TRADITIONAL = "們這個來會嗎沒說為對還過樣時開現給點讓謝別話見兒媽發當該經愛覺問間訴誰錯進歡國關"
  .. "無車爾應電認長幫動請實機殺親東帶種頭學兩許錢體將馬記題邊結辦剛總變場難氣談計處備"
  .. "門員試證羅戰樂隊與遠須師約號報夠醫興槍決傷聲識軍亞內運貝寶選達擊飛買單蘭擔護續條"
  .. "論絕張繼麗瘋寫簡壞緊鐘裝盡維強視議況靜聯險業務數禮煩隨統輕轉賽調卻惡講線復類書傳"
  .. "萊風歲終腦連閉夢組倫趕彈滿參費節戲飯爭圖監區責瑪語極塊藥討奧術權賣團導凱樓標義領"
  .. "換華顧熱斷納驚贏產臉錄僅獨靈衛亂負釋觀獄懷資歷頓喬則絲擇習麥顯畫諾檢設魚騙級脫碼"
  .. "滾倆毀棄雖練驗厭爺薩嚴預職園堅劇專紀嚇誤聞規館稱丟謊慮舉腳圍臨養尋讀紅遺謀魯衝獲"
  .. "敗順擾蘇眾響際態煙遲測細貨臟雞勞壓諒戶擁創勝輛屬譯敵溫狀燒嘗蓋鎮湯漢頂陽質賭雜畢"
  .. "網攝樹榮較簽紐聰輸戀銀鎖營邁龍擺搶軟鏡筆訓廢偉項憐厲誕藝島餓課審歐協詞貴謂貓輪獎"
  .. "紙療輩織滅環鳥揮婦隱優庫憶異廳執掛猶燈勢爛獵鐵黃綁藍鑰廚歸訪鬧誠騎舊殘賺檔層豬盤"
  .. "襲褲陰駕淨啟紹陸奮財補鮮餅讚勁觸牆偽脅閃編黨罰艦慶鄉潛帥絡暫賞訊鮑損禱顆搖掃懼慣"
  .. "農賓評膽競銷宮陣慘獸奪純構額郵帳吶盧載徹訂違拋罷虛擋賴穩頻盜獻駛減針穌緒茲鍵噓礙"
  .. "鑽詩紋劍賬圓烏廁喲潔顏賤遜韋階辭閣犧綠偵臥喪灘貼憑蕩婭濟儀辯購撐譽醬億飲鄰驕軸寬"
  .. "橋閑喚繞懲緣誘恥瞞闖曉災賈嬰漸竊囉傾鈴繩訝騷輯夾縮掙鏈孫積鋼磯徑禍膚壯償艱韓艙驅"
  .. "賀罵劑飾齡賊澤牽倉幣憤噴蠻凍窮隸勵齊遙軌諷暈濕脈陳縫惱鉤虧詛賜撫憂礦匯鈕債棟俠涼"
  .. "販診遞纏賦膠腸蘿墜諜撿諸邏齒彌斃睜獅淚瓊塵側鷹擠縱鯨彎賠侶緩襯寵攔轟詳潰尷詢誒叢"
  .. "籃悶稅妝饒頁懸嘆貸灣骯勸龜癮績擴謬檳揚糾釘冊鎊謎儲釣譜贖爐肅窩薦潤溝欄攪緝壘懶霧"
  .. "鯊謹誼嗚籌鋪籠鵝殼詐貧鑑墳騰傘塢飽詭墮貪鋒輝橫蒼飢刪渾撥謠紳龐蠟嘍蝦貢嚨悅撲閱鴉"
  .. "訣欖剝銬燭繪劉燙鄧窺攜搗贛蓮襪唄勛鍊濃鴨躍嬸嘔礎輔廂壽娛廟鹽鏢墊攤覽廈顛綜樁驢壇"
  .. "餡駐檸湊鍋崗頑囑擬餌憲羨淺莖紛擱蟻櫻摯櫥巋漿瘲鳴聾岡訟絞晉鱷飄腫懺灑腎賄紗剎豈廄"
  .. "鬚"
local HAN_VARIANT = {}
for ch in gmatch(SIMPLIFIED, "[\228-\233][\128-\191][\128-\191]") do HAN_VARIANT[ch] = "zhCN" end
for ch in gmatch(TRADITIONAL, "[\228-\233][\128-\191][\128-\191]") do HAN_VARIANT[ch] = "zhTW" end

-- -> "zhCN" | "zhTW". A tie (no diagnostic character) goes to the user's own Chinese, else zhCN.
local function hanVariant(s, userLang)
  local simp, trad = 0, 0
  for ch in gmatch(s, "[\228-\233][\128-\191][\128-\191]") do
    local v = HAN_VARIANT[ch]
    if v == "zhCN" then simp = simp + 1 elseif v == "zhTW" then trad = trad + 1 end
  end
  if trad > simp then return "zhTW" end
  if simp > trad then return "zhCN" end
  if userLang == "zhTW" or userLang == "zhCN" then return userLang end
  return "zhCN"
end
Script.HanVariant = hanVariant

-- True when the byte pair at i is one of the Ukrainian-only letters є і ї ґ (either case).
local function isUkrainianLetter(s, i)
  local b1, b2 = byte(s, i), byte(s, i + 1)
  if b1 == 0xD1 then return b2 == 0x94 or b2 == 0x96 or b2 == 0x97 end
  if b1 == 0xD0 then return b2 == 0x84 or b2 == 0x86 or b2 == 0x87 end
  if b1 == 0xD2 then return b2 == 0x90 or b2 == 0x91 end
  return false
end

---------------------------------------------------------------------------------------------------
-- Detect(text, userLang) -> script, lang, counts
--   script: "Cyrl" | "Hang" | "Hani" | "Kana" | "Latn" | "Mixed" | "None"
--   lang:   "ru" | "uk" | "ko" | "zhCN" | "zhTW" | "ja" | "en" | "de" | "fr" | "es" | "it" | "pl" | "pt" | nil
--   counts: { cyr, hangul, han, kana, latin, digit } letters per class (hangul includes jamo)
-- userLang only breaks a simplified/traditional tie for a reader of Chinese.
---------------------------------------------------------------------------------------------------
function Script.Detect(text, userLang)
  local counts = { cyr = 0, hangul = 0, han = 0, kana = 0, latin = 0, digit = 0 }
  if type(text) ~= "string" or text == "" then return "None", nil, counts end
  -- Whole links go first (their [Item Name] is game text in the client's language, not the
  -- player's), then the remaining escape codes.
  local s = text
  if find(s, "|H", 1, true) then s = gsub(s, "|H.-|h.-|h", " ") end
  s = Utf8.StripCodes(s)
  local n, i = #s, 1
  local uk = false
  while i <= n do
    local cls, len = classAt(s, i)
    if cls == "latin" or cls == "latin1" then
      counts.latin = counts.latin + 1
    elseif cls == "cyr" then
      counts.cyr = counts.cyr + 1
      if not uk and isUkrainianLetter(s, i) then uk = true end
    elseif cls == "hangul" or cls == "jamo" then
      counts.hangul = counts.hangul + 1
    elseif cls == "han" then
      counts.han = counts.han + 1
    elseif cls == "kana" then
      counts.kana = counts.kana + 1
    elseif cls == "digit" then
      counts.digit = counts.digit + 1
    end
    i = i + len
  end

  local cyr, hangul, han, kana, latin = counts.cyr, counts.hangul, counts.han, counts.kana, counts.latin
  local lowered                                    -- computed only when the Latin vote is needed
  local function voteLatin()
    if not lowered then lowered = Utf8.Lower(s) end
    return (latinVote(lowered))
  end

  local script, lang
  if hangul >= 1 then script, lang = "Hang", "ko"
  elseif kana >= 1 then script, lang = "Kana", "ja"
  elseif han >= 1 then script, lang = "Hani", hanVariant(s, userLang)
  elseif cyr >= 2 then script, lang = "Cyrl", uk and "uk" or "ru"
  elseif latin >= 2 then script, lang = "Latn", voteLatin()
  else return "None", nil, counts end

  -- Mixed: the dominant class holds < 70% of the letters and at least two classes have >= 2 letters.
  local total = cyr + hangul + han + kana + latin
  local dom, domClass, withTwo = 0, nil, 0
  if cyr > dom then dom, domClass = cyr, "cyr" end
  if hangul > dom then dom, domClass = hangul, "hangul" end
  if han > dom then dom, domClass = han, "han" end
  if kana > dom then dom, domClass = kana, "kana" end
  if latin > dom then dom, domClass = latin, "latin" end
  if cyr >= 2 then withTwo = withTwo + 1 end
  if hangul >= 2 then withTwo = withTwo + 1 end
  if han >= 2 then withTwo = withTwo + 1 end
  if kana >= 2 then withTwo = withTwo + 1 end
  if latin >= 2 then withTwo = withTwo + 1 end
  if total > 0 and dom / total < 0.7 and withTwo >= 2 then
    script = "Mixed"
    if domClass == "cyr" then lang = uk and "uk" or "ru"
    elseif domClass == "hangul" then lang = "ko"
    elseif domClass == "han" then lang = hanVariant(s, userLang)
    elseif domClass == "kana" then lang = "ja"
    else lang = voteLatin() end
  end
  return script, lang, counts
end

-- The pack that reads a detected language: Ukrainian lines are read with the Russian pack (shared
-- vocabulary); everything else maps to itself. nil for languages without a pack (ja).
function Script.PackLang(lang)
  if lang == "uk" then return "ru" end
  if lang == "en" or (lang and CT.LANGS[lang]) then return lang end
  return nil
end

-- True when the client offers C_Intl (Forever beta). Recorded in /ct dump; a pack's Segment hook may
-- use C_Intl.FindBreaks when it exists, but nothing requires it.
function Script.HasIntl()
  return rawget(_G, "C_Intl") ~= nil
end
