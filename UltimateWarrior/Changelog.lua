-- Ultimate Warrior - notes of the latest version, for Ultimate Combat's "What's new"
-- window. Every entry has its text in all 12 languages (enUS is the fallback).
local _, ns = ...
if ns.skip then return end

ns.changelog = {
    added = {},
    changed = {},
    fixed = {
        {
            enUS = [=[**Victory Rush: less work in big fights.** The addon looks for dying enemies on the nameplates at most 10 times a second, instead of up to 50. This should reduce FPS drops in big pulls. The Victory Rush alert works as before.]=],
            deDE = [=[**Siegesrausch: weniger Arbeit in großen Kämpfen.** Das Addon sucht auf den Namensplaketten höchstens 10-mal pro Sekunde nach sterbenden Gegnern, statt bis zu 50-mal. Das sollte FPS-Einbrüche bei großen Pulls verringern. Der Hinweis für Siegesrausch funktioniert wie bisher.]=],
            frFR = [=[**Ruée victorieuse : moins de travail dans les grands combats.** L'addon cherche les ennemis mourants sur les barres de nom au plus 10 fois par seconde, au lieu de 50 fois au maximum. Cela devrait réduire les chutes de FPS lors des gros pulls. L'alerte de Ruée victorieuse fonctionne comme avant.]=],
            esES = [=[**Carga victoriosa: menos trabajo en los combates grandes.** El addon busca enemigos moribundos en las placas de nombre como máximo 10 veces por segundo, en lugar de hasta 50. Esto debería reducir las caídas de FPS en los pulls grandes. La alerta de Carga victoriosa funciona como antes.]=],
            esMX = [=[**Carga victoriosa: menos trabajo en los combates grandes.** El addon busca enemigos moribundos en las placas de nombre como máximo 10 veces por segundo, en lugar de hasta 50. Esto debería reducir las caídas de FPS en los pulls grandes. La alerta de Carga victoriosa funciona como antes.]=],
            itIT = [=[**Carica della vittoria: meno lavoro nei combattimenti numerosi.** L'addon cerca i nemici morenti sulle barre dei nomi al massimo 10 volte al secondo, invece di fino a 50. Questo dovrebbe ridurre i cali di FPS nei pull numerosi. L'avviso di Carica della vittoria funziona come prima.]=],
            ptBR = [=[**Investida da Vitória: menos trabalho em lutas grandes.** O addon procura inimigos morrendo nas placas de nome no máximo 10 vezes por segundo, em vez de até 50. Isso deve reduzir as quedas de FPS em pulls grandes. O alerta de Investida da Vitória funciona como antes.]=],
            ruRU = [=[**Победный рывок: меньше работы в больших боях.** Аддон ищет погибающих противников на табличках с именами не чаще 10 раз в секунду вместо 50. Это должно уменьшить падения FPS в больших пулах. Оповещение о Победном рывке работает как прежде.]=],
            koKR = [=[**승리의 쇄도: 대규모 전투에서 작업 감소.** 애드온이 이름표에서 죽는 적을 찾는 횟수가 초당 최대 50번에서 최대 10번으로 줄었습니다. 대규모 전투에서 FPS 저하가 줄어들 것입니다. 승리의 쇄도 알림은 이전과 똑같이 작동합니다.]=],
            zhCN = [=[**胜利冲锋：大型战斗中的工作更少。** 插件现在每秒最多在姓名板上查找 10 次死亡的敌人，而不是最多 50 次。这应能减少大规模拉怪时的掉帧。胜利冲锋的提醒与以前一样。]=],
            zhTW = [=[**勝利衝擊：大型戰鬥中的工作更少。** 插件現在每秒最多在名條上尋找 10 次死亡的敵人，而不是最多 50 次。這應能減少大量拉怪時的掉幀。勝利衝擊的提醒與以前一樣。]=],
            caES = [=[**Càrrega victoriosa: menys feina en els combats grans.** L'addon busca enemics moribunds a les plaques de nom com a màxim 10 vegades per segon, en lloc de fins a 50. Això hauria de reduir les caigudes de FPS en els pulls grans. L'avís de Càrrega victoriosa funciona com abans.]=],
        },
    },
}
