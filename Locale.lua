local _, NS = ...
NS.title = "NEXT! Connect"
local keys = {"waiting","incompatible","ready","empty","enable","disable","retry","active","disabled",
    "missing","unsupported","pending","error","paused","starting","unavailable","waitingCore"}
local translations = {
    enUS={"Install or enable NEXT! 2.0.","Update NEXT! and Connect together.","Connected to NEXT!",
        "No integrations installed.","Enable","Disable","Retry","Active","Disabled","Missing addon",
        "Incompatible","After combat","Error","Paused","Starting","Waiting for addon","Waiting for NEXT!"},
    deDE={"NEXT! 2.0 installieren oder aktivieren.","NEXT! und Connect gemeinsam aktualisieren.","Mit NEXT! verbunden",
        "Keine Integrationen installiert.","Aktivieren","Deaktivieren","Erneut prüfen","Aktiv","Deaktiviert","Addon fehlt",
        "Inkompatibel","Nach dem Kampf","Fehler","Pausiert","Startet","Wartet auf Addon","Wartet auf NEXT!"},
    esES={"Instala o activa NEXT! 2.0.","Actualiza NEXT! y Connect a la vez.","Conectado a NEXT!",
        "No hay integraciones instaladas.","Activar","Desactivar","Reintentar","Activa","Desactivada","Falta el accesorio",
        "Incompatible","Tras el combate","Error","En pausa","Iniciando","Esperando al accesorio","Esperando a NEXT!"},
    frFR={"Installez ou activez NEXT! 2.0.","Mettez à jour NEXT! et Connect ensemble.","Connecté à NEXT!",
        "Aucune intégration installée.","Activer","Désactiver","Réessayer","Active","Désactivée","Extension absente",
        "Incompatible","Après le combat","Erreur","En pause","Démarrage","En attente de l’extension","En attente de NEXT!"},
    itIT={"Installa o attiva NEXT! 2.0.","Aggiorna NEXT! e Connect insieme.","Connesso a NEXT!",
        "Nessuna integrazione installata.","Attiva","Disattiva","Riprova","Attiva","Disattivata","AddOn mancante",
        "Incompatibile","Dopo lo scontro","Errore","In pausa","Avvio","In attesa dell’addon","In attesa di NEXT!"},
    ptBR={"Instale ou ative o NEXT! 2.0.","Atualize o NEXT! e o Connect juntos.","Conectado ao NEXT!",
        "Nenhuma integração instalada.","Ativar","Desativar","Tentar de novo","Ativa","Desativada","Addon ausente",
        "Incompatível","Após o combate","Erro","Pausada","Iniciando","Aguardando addon","Aguardando NEXT!"},
    trTR={"NEXT! 2.0 sürümünü kur veya etkinleştir.","NEXT! ve Connect’i birlikte güncelle.","NEXT! bağlantısı kuruldu",
        "Yüklü entegrasyon yok.","Etkinleştir","Devre dışı bırak","Tekrar dene","Etkin","Devre dışı","Eklenti eksik",
        "Uyumsuz","Savaş sonrası","Hata","Duraklatıldı","Başlatılıyor","Eklenti bekleniyor","NEXT! bekleniyor"},
    ruRU={"Установите или включите NEXT! 2.0.","Обновите NEXT! и Connect вместе.","Подключено к NEXT!",
        "Нет установленных интеграций.","Включить","Отключить","Повторить","Активна","Отключена","Нет аддона",
        "Несовместимо","После боя","Ошибка","Приостановлено","Запуск","Ожидание аддона","Ожидание NEXT!"},
    zhCN={"请安装或启用 NEXT! 2.0。","请同时更新 NEXT! 和 Connect。","已连接 NEXT!",
        "未安装集成插件。","启用","禁用","重试","已激活","已禁用","缺少插件",
        "不兼容","战斗结束后","错误","已暂停","启动中","等待插件","等待 NEXT!"},
    zhTW={"請安裝或啟用 NEXT! 2.0。","請同時更新 NEXT! 和 Connect。","已連線至 NEXT!",
        "尚未安裝整合套件。","啟用","停用","重試","已啟用","已停用","缺少插件",
        "不相容","戰鬥結束後","錯誤","已暫停","啟動中","等待插件","等待 NEXT!"},
    jaJP={"NEXT! 2.0 をインストールまたは有効にしてください。","NEXT! と Connect を同時に更新してください。","NEXT! に接続済み",
        "連携プラグインがありません。","有効化","無効化","再試行","有効","無効","アドオンなし",
        "非対応","戦闘終了後","エラー","一時停止","起動中","アドオン待機中","NEXT! 待機中"},
    koKR={"NEXT! 2.0을 설치하거나 활성화하세요.","NEXT!와 Connect를 함께 업데이트하세요.","NEXT! 연결됨",
        "설치된 연동 플러그인이 없습니다.","활성화","비활성화","다시 시도","활성","비활성","애드온 없음",
        "호환되지 않음","전투 종료 후","오류","일시 중지","시작 중","애드온 대기 중","NEXT! 대기 중"},
}
translations.esMX = translations.esES
translations.ptPT = translations.ptBR
local hints = {
    enUS={"Detected %s. To use it with Next!, install the optional plugin Next! for %s.", "Don't show again", "Hints enabled"},
    deDE={"%s erkannt. Installiere das optionale Plugin Next! for %s, wenn du das Addon mit Next! nutzen möchtest.", "Nicht mehr anzeigen", "Hinweise aktiviert"},
    esES={"Se ha detectado %s. Para usarlo con Next!, instala el plugin opcional Next! for %s.", "No volver a mostrar", "Avisos activados"},
    frFR={"%s détecté. Pour l’utiliser avec Next!, installez le plugin facultatif Next! for %s.", "Ne plus afficher", "Conseils activés"},
    trTR={"%s algılandı. Next! ile kullanmak için isteğe bağlı Next! for %s modülünü kur.", "Bir daha gösterme", "İpuçları açık"},
    zhCN={"检测到 %s。如需与 Next! 联动，请安装可选模块 Next! for %s。", "不再显示", "已启用提示"},
    ptBR={"%s detectado. Para usar com Next!, instale o plugin opcional Next! for %s.", "Não mostrar novamente", "Dicas ativadas"},
    itIT={"Rilevato %s. Per usarlo con Next!, installa il plugin facoltativo Next! for %s.", "Non mostrare più", "Suggerimenti attivati"},
    koKR={"%s 애드온이 감지되었습니다. Next!와 연동하려면 선택 플러그인 Next! for %s를 설치하세요.", "다시 표시하지 않기", "알림 켜짐"},
    jaJP={"%s を検出しました。Next! と連携するには、任意のプラグイン Next! for %s をインストールしてください。", "今後表示しない", "ヒントを有効にしました"},
    zhTW={"偵測到 %s。若要搭配 Next! 使用，請安裝選用模組 Next! for %s。", "不再顯示", "已啟用提示"},
    ruRU={"Обнаружен аддон %s. Для интеграции с Next! установите дополнительный плагин Next! for %s.", "Больше не показывать", "Подсказки включены"},
}
hints.esMX, hints.ptPT = hints.esES, hints.ptBR
function NS.Locale(locale)
    local values,labels = translations[locale] or translations.enUS, {}
    for i,key in ipairs(keys) do labels[key] = values[i] end
    local tips = hints[locale] or hints.enUS
    labels.suggest,labels.mute,labels.unmute = tips[1],tips[2],tips[3]
    return labels
end
NS.L = NS.Locale(GetLocale())
