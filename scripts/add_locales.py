#!/usr/bin/env python3
"""Add zh-Hant / ko / fr / de / it / pt-BR / es / vi to Localizable.xcstrings."""

from __future__ import annotations

import json
from pathlib import Path

import zhconv

ROOT = Path(__file__).resolve().parents[1]
LANGS = ["zh-Hant", "ko", "fr", "de", "it", "pt-BR", "es", "vi"]
CATALOGS = [
    ROOT / "ReadSnap" / "Localizable.xcstrings",
    ROOT / "ShareExtension" / "Localizable.xcstrings",
]


def U(v: str) -> dict:
    return {"stringUnit": {"state": "translated", "value": v}}


def pack(ko, fr, de, it, pt, es, vi) -> dict:
    return {
        "ko": ko,
        "fr": fr,
        "de": de,
        "it": it,
        "pt-BR": pt,
        "es": es,
        "vi": vi,
    }


# key -> non-Hant translations (Hant derived from zh-Hans via zhconv)
T: dict[str, dict[str, str]] = {
    " · 想法：": pack(
        " · 생각: ", " · Pensée : ", " · Gedanke: ", " · Pensiero: ",
        " · Pensamento: ", " · Pensamiento: ", " · Suy nghĩ: ",
    ),
    " · 来源：%@": pack(
        " · 출처: %@", " · Source : %@", " · Quelle: %@", " · Fonte: %@",
        " · Fonte: %@", " · Fuente: %@", " · Nguồn: %@",
    ),
    "%@ · %@": pack("%@ · %@", "%@ · %@", "%@ · %@", "%@ · %@", "%@ · %@", "%@ · %@", "%@ · %@"),
    "%@ · %@ · 来自 %@": pack(
        "%@ · %@ · %@에서", "%@ · %@ · de %@", "%@ · %@ · von %@", "%@ · %@ · da %@",
        "%@ · %@ · de %@", "%@ · %@ · de %@", "%@ · %@ · từ %@",
    ),
    "%@ · %lld 条": pack(
        "%@ · %lld개", "%@ · %lld", "%@ · %lld", "%@ · %lld",
        "%@ · %lld", "%@ · %lld", "%@ · %lld",
    ),
    "%lld 条": pack("%lld개", "%lld", "%lld", "%lld", "%lld", "%lld", "%lld"),
    "%lld 条想法": pack(
        "생각 %lld개", "%lld pensées", "%lld Gedanken", "%lld pensieri",
        "%lld pensamentos", "%lld pensamientos", "%lld suy nghĩ",
    ),
    "Markdown": pack("Markdown", "Markdown", "Markdown", "Markdown", "Markdown", "Markdown", "Markdown"),
    "OCR · 识别文字，点击可编辑": pack(
        "OCR · 탭하여 편집", "OCR · Appuyer pour modifier", "OCR · Tippen zum Bearbeiten",
        "OCR · Tocca per modificare", "OCR · Toque para editar", "OCR · Toca para editar",
        "OCR · Chạm để sửa",
    ),
    "ReadSnap-%@-预览.html": pack(
        "ReadSnap-%@-Preview.html", "ReadSnap-%@-Apercu.html", "ReadSnap-%@-Vorschau.html",
        "ReadSnap-%@-Anteprima.html", "ReadSnap-%@-Previa.html", "ReadSnap-%@-VistaPrevia.html",
        "ReadSnap-%@-XemTruoc.html",
    ),
    "capture.nameShot": pack(
        "스크린샷 이름 짓기", "Nommer cette capture", "Screenshot benennen",
        "Dai un nome allo screenshot", "Nomear esta captura", "Nombra esta captura",
        "Đặt tên ảnh chụp này",
    ),
    "capture.nameText": pack(
        "이 발췌에 이름 짓기", "Nommer cet extrait", "Diesen Auszug benennen",
        "Dai un nome a questo estratto", "Nomear este trecho", "Nombra este extracto",
        "Đặt tên đoạn trích này",
    ),
    "capture.recognized": pack(
        "기기에서 인식됨 · 발췌에서 편집 가능",
        "Reconnu sur l’appareil · modifiable dans l’extrait",
        "Auf dem Gerät erkannt · im Auszug bearbeitbar",
        "Riconosciuto sul dispositivo · modificabile nell’estratto",
        "Reconhecido no dispositivo · editável no trecho",
        "Reconocido en el dispositivo · editable en el extracto",
        "Nhận dạng trên máy · chỉnh trong đoạn trích",
    ),
    "capture.save": pack("저장", "Enregistrer", "Sichern", "Salva", "Salvar", "Guardar", "Lưu"),
    "capture.thoughtHint": pack(
        "줄바꿈으로 생각 쓰기…", "Nouvelle ligne pour une pensée…", "Neue Zeile für einen Gedanken…",
        "Nuova riga per un pensiero…", "Nova linha para um pensamento…", "Nueva línea para un pensamiento…",
        "Xuống dòng để viết suy nghĩ…",
    ),
    "capture.title": pack(
        "ReadSnap에 저장", "Enregistrer dans ReadSnap", "In ReadSnap speichern",
        "Salva in ReadSnap", "Salvar no ReadSnap", "Guardar en ReadSnap", "Lưu vào ReadSnap",
    ),
    "capture.titlePh": pack(
        "무엇에 관한 건가요? (선택)", "De quoi s’agit-il ? (facultatif)", "Worum geht’s? (optional)",
        "Di cosa si tratta? (facoltativo)", "Sobre o que é? (opcional)", "¿De qué trata? (opcional)",
        "Nói về điều gì? (tuỳ chọn)",
    ),
    "common.undo": pack("실행 취소", "Annuler", "Widerrufen", "Annulla", "Desfazer", "Deshacer", "Hoàn tác"),
    "common.undone": pack("실행 취소됨", "Annulé", "Widerrufen", "Annullato", "Desfeito", "Deshecho", "Đã hoàn tác"),
    "compose.placeholder": pack(
        "첫 줄이 제목이 됩니다\n둘째 줄부터는 원문입니다",
        "La première ligne devient le titre\nÀ partir de la deuxième ligne : le texte source",
        "Die erste Zeile wird zum Titel\nAb der zweiten Zeile: der Quelltext",
        "La prima riga diventa il titolo\nDalla seconda riga in poi è la fonte",
        "A primeira linha vira o título\nA partir da segunda linha é a fonte",
        "La primera línea será el título\nDesde la segunda línea es la fuente",
        "Dòng đầu thành tiêu đề\nTừ dòng hai trở đi là nguyên văn",
    ),
    "compose.previewBodyOnly": pack(
        "원문은 2번째 줄부터 저장", "Source enregistrée à partir de la ligne 2",
        "Quelle ab Zeile 2 gespeichert", "Fonte salvata dalla riga 2",
        "Fonte salva a partir da linha 2", "Fuente guardada desde la línea 2",
        "Nguyên văn lưu từ dòng 2",
    ),
    "compose.previewEmpty": pack(
        "첫 줄이 제목이 됩니다", "La première ligne devient le titre", "Die erste Zeile wird zum Titel",
        "La prima riga diventa il titolo", "A primeira linha vira o título",
        "La primera línea será el título", "Dòng đầu thành tiêu đề",
    ),
    "compose.previewTitle %@": pack(
        "제목: %@ · 원문은 2번째 줄부터", "Titre : %@ · source à partir de la ligne 2",
        "Titel: %@ · Quelle ab Zeile 2", "Titolo: %@ · fonte dalla riga 2",
        "Título: %@ · fonte a partir da linha 2", "Título: %@ · fuente desde la línea 2",
        "Tiêu đề: %@ · nguyên văn từ dòng 2",
    ),
    "compose.previewTitleOnly %@": pack(
        "제목: %@ · 아직 원문 없음", "Titre : %@ · pas encore de corps source",
        "Titel: %@ · noch kein Quelltext", "Titolo: %@ · ancora nessun corpo fonte",
        "Título: %@ · ainda sem corpo da fonte", "Título: %@ · aún sin cuerpo de fuente",
        "Tiêu đề: %@ · chưa có nguyên văn",
    ),
    "compose.save": pack("저장", "Enregistrer", "Sichern", "Salva", "Salvar", "Guardar", "Lưu"),
    "compose.tagPlaceholder": pack(
        "태그 (기본 #직접 작성)", "Tag (par défaut #Note manuelle)", "Tag (Standard #Manuelle Notiz)",
        "Tag (predefinito #Nota manuale)", "Tag (padrão #Nota manual)", "Etiqueta (predet. #Nota manual)",
        "Thẻ (mặc định #Ghi thủ công)",
    ),
    "compose.title": pack(
        "새 텍스트 메모", "Nouvelle note", "Neue Notiz", "Nuova nota",
        "Nova nota", "Nueva nota", "Ghi chú mới",
    ),
    "detail.done": pack("완료", "OK", "Fertig", "Fine", "Concluído", "Listo", "Xong"),
    "detail.noThought": pack(
        "아직 생각이 없습니다. 서두르지 마세요 — 원할 때 아래에서 추가하세요.",
        "Pas encore de pensée. Pas de précipitation — ajoutez-en une quand vous voulez, ci-dessous.",
        "Noch keine Gedanken. Keine Eile — fügen Sie unten jederzeit einen hinzu.",
        "Nessun pensiero ancora. Niente fretta — aggiungine uno quando vuoi, qui sotto.",
        "Ainda sem pensamentos. Sem pressa — adicione um quando quiser, abaixo.",
        "Aún no hay pensamientos. Sin prisa — añade uno cuando quieras, abajo.",
        "Chưa có suy nghĩ. Không vội — thêm bên dưới khi bạn muốn.",
    ),
    "detail.tagAdd": pack("＋ 태그", "＋ Tag", "＋ Tag", "＋ Tag", "＋ Tag", "＋ Etiqueta", "＋ Thẻ"),
    "detail.tagAddBtn": pack("추가", "Ajouter", "Hinzufügen", "Aggiungi", "Adicionar", "Añadir", "Thêm"),
    "detail.tagClose": pack("닫기", "Fermer", "Schließen", "Chiudi", "Fechar", "Cerrar", "Đóng"),
    "detail.tagDeleteA11y %@": pack(
        "%@ 태그 삭제", "Supprimer le tag %@", "Tag %@ löschen", "Elimina tag %@",
        "Excluir tag %@", "Eliminar etiqueta %@", "Xóa thẻ %@",
    ),
    "detail.tagEmpty": pack(
        "아직 태그 없음 · 책 이름이나 주제를 추가해 나중에 찾기 쉽게",
        "Pas encore de tags · Ajoutez un livre ou un sujet pour le retrouver plus tard",
        "Noch keine Tags · Buch oder Thema hinzufügen, um es später zu finden",
        "Nessun tag · Aggiungi un libro o un tema per ritrovarlo",
        "Ainda sem tags · Adicione um livro ou tema para achar depois",
        "Aún sin etiquetas · Añade un libro o tema para encontrarlo luego",
        "Chưa có thẻ · Thêm tên sách hoặc chủ đề để dễ tìm sau",
    ),
    "detail.tagInputPh": pack(
        "새 태그, 예: 책 제목…", "Nouveau tag, p. ex. un titre…", "Neuer Tag, z. B. Buchtitel…",
        "Nuovo tag, es. un titolo…", "Nova tag, ex.: título de livro…", "Nueva etiqueta, p. ej. un título…",
        "Thẻ mới, ví dụ tên sách…",
    ),
    "detail.tagRecent": pack(
        "최근 사용", "Récemment utilisés", "Zuletzt verwendet", "Usati di recente",
        "Usados recentemente", "Usadas recientemente", "Dùng gần đây",
    ),
    "detail.tagSheetSub": pack(
        "정리용: 책, 주제, 원하는 방식대로",
        "Pour classer : livre, sujet, comme vous voulez",
        "Zum Ordnen: Buch, Thema, wie Sie mögen",
        "Per archiviare: libro, tema, come preferisci",
        "Para organizar: livro, tema, como quiser",
        "Para archivar: libro, tema, como quieras",
        "Để phân loại: sách, chủ đề, tuỳ bạn",
    ),
    "detail.tagSheetTitle": pack("태그", "Tags", "Tags", "Tag", "Tags", "Etiquetas", "Thẻ"),
    "legal.restore": pack(
        "구입 항목 복원", "Restaurer les achats", "Käufe wiederherstellen", "Ripristina acquisti",
        "Restaurar compras", "Restaurar compras", "Khôi phục mua hàng",
    ),
    "license.banner.free %lld %lld": pack(
        "체험 종료 · 무료 플랜은 %lld개 보관 (현재 %lld개)",
        "Essai terminé · L’offre gratuite conserve %lld notes (actuellement %lld)",
        "Testphase beendet · Free behält %lld Notizen (jetzt %lld)",
        "Prova terminata · Il piano gratuito tiene %lld note (ora %lld)",
        "Teste encerrado · O plano gratuito guarda %lld notas (agora %lld)",
        "Prueba terminada · El plan gratis guarda %lld notas (ahora %lld)",
        "Hết dùng thử · Gói miễn phí giữ %lld ghi chú (hiện %lld)",
    ),
    "license.banner.learn": pack(
        "자세히 ›", "En savoir plus ›", "Mehr erfahren ›", "Scopri di più ›",
        "Saiba mais ›", "Más información ›", "Tìm hiểu ›",
    ),
    "license.banner.premium": pack(
        "프리미엄 · 한 번 구매로 모든 기능 이용",
        "Premium · Achat unique, toutes les fonctions",
        "Premium · Einmalkauf, alle Funktionen",
        "Premium · Acquisto una tantum, tutte le funzioni",
        "Premium · Compra única, todos os recursos",
        "Premium · Compra única, todas las funciones",
        "Premium · Mua một lần, mọi tính năng",
    ),
    "license.banner.trial %lld %lld": pack(
        "전체 기능 체험 중 · %lld일 남음. 이후 무료는 %lld개 보관.",
        "Essai complet · %lld j restants. Ensuite l’offre gratuite garde %lld notes.",
        "Voller Test · noch %lld Tage. Danach Free mit %lld Notizen.",
        "Prova completa · %lld giorni rimasti. Poi il piano gratuito tiene %lld note.",
        "Teste completo · %lld dias restantes. Depois o gratuito guarda %lld notas.",
        "Prueba completa · %lld días restantes. Luego el gratis guarda %lld notas.",
        "Đang dùng thử đủ tính năng · còn %lld ngày. Sau đó miễn phí giữ %lld ghi chú.",
    ),
    "license.banner.upgrade": pack(
        "업그레이드 ›", "Passer à Premium ›", "Upgrade ›", "Passa a Premium ›",
        "Fazer upgrade ›", "Mejorar ›", "Nâng cấp ›",
    ),
    "license.error.noProduct": pack(
        "상품을 불러올 수 없습니다. 네트워크를 확인한 뒤 다시 시도하세요.",
        "Impossible de charger le produit. Vérifiez le réseau et réessayez.",
        "Produkt konnte nicht geladen werden. Netzwerk prüfen und erneut versuchen.",
        "Impossibile caricare il prodotto. Controlla la rete e riprova.",
        "Não foi possível carregar o produto. Verifique a rede e tente de novo.",
        "No se pudo cargar el producto. Revisa la red e inténtalo de nuevo.",
        "Không tải được sản phẩm. Kiểm tra mạng rồi thử lại.",
    ),
    "license.error.noPurchase": pack(
        "이 Apple 계정에서 복원할 구입을 찾지 못했습니다.",
        "Aucun achat précédent trouvé pour ce compte Apple.",
        "Kein früherer Kauf für diesen Apple-Account gefunden.",
        "Nessun acquisto precedente trovato per questo account Apple.",
        "Nenhuma compra anterior encontrada nesta Conta Apple.",
        "No se encontró ninguna compra previa en esta cuenta de Apple.",
        "Không tìm thấy giao dịch mua trước đó cho Tài khoản Apple này.",
    ),
    "license.error.title": pack(
        "문제가 발생했습니다", "Une erreur s’est produite", "Etwas ist schiefgelaufen",
        "Qualcosa è andato storto", "Algo deu errado", "Algo salió mal", "Đã xảy ra lỗi",
    ),
    "license.feature.export.sub": pack(
        "선택한 노트를 한 번에 묶어 보관·공유",
        "Regroupez les notes sélectionnées — archivez et partagez d’un coup",
        "Ausgewählte Notizen einmal packen — archivieren und teilen",
        "Impacchetta le note selezionate — archivia e condividi in un colpo",
        "Empacote as notas selecionadas — arquive e compartilhe de uma vez",
        "Empaqueta las notas seleccionadas — archiva y comparte de una vez",
        "Gói các ghi chú đã chọn — lưu trữ và chia sẻ một lần",
    ),
    "license.feature.export.tag": pack(
        "긴 이미지 · TXT", "Image · TXT", "Bild · TXT", "Immagine · TXT",
        "Imagem · TXT", "Imagen · TXT", "Ảnh dài · TXT",
    ),
    "license.feature.export.title": pack(
        "일괄 내보내기", "Export par lot", "Stapelexport", "Esportazione in blocco",
        "Exportação em lote", "Exportación por lotes", "Xuất hàng loạt",
    ),
    "license.feature.family.sub": pack(
        "한 번 구매하면 가족도 사용 가능",
        "Achetez une fois — votre famille peut aussi l’utiliser",
        "Einmal kaufen — die Familie kann es auch nutzen",
        "Compra una volta — anche la famiglia può usarlo",
        "Compre uma vez — sua família também pode usar",
        "Compra una vez — tu familia también puede usarlo",
        "Mua một lần — cả gia đình dùng được",
    ),
    "license.feature.templates.sub": pack(
        "모든 카드 레이아웃 전환 — 단일 카드 공유는 계속 무료",
        "Changez toutes les mises en page — le partage d’une carte reste gratuit",
        "Alle Kartenlayouts wechseln — Einzelkarte teilen bleibt kostenlos",
        "Cambia tutti i layout — la condivisione di una carta resta gratis",
        "Troque todos os layouts — compartilhar um cartão continua grátis",
        "Cambia todos los diseños — compartir una tarjeta sigue gratis",
        "Đổi mọi bố cục thẻ — chia sẻ một thẻ vẫn miễn phí",
    ),
    "license.feature.templates.title": pack(
        "모든 카드 템플릿", "Tous les modèles de carte", "Alle Kartenvorlagen",
        "Tutti i modelli di carta", "Todos os modelos de cartão", "Todas las plantillas de tarjeta",
        "Mọi mẫu thẻ",
    ),
    "license.feature.unlimited.sub": pack(
        "노트 수 제한 없음 — 떠오른 만큼 기록",
        "Sans limite de notes — gardez toutes vos idées",
        "Kein Notizlimit — so viele Funken wie Sie finden",
        "Nessun limite di note — tieni tutte le ispirazioni",
        "Sem limite de notas — guarde quantas ideias quiser",
        "Sin límite de notas — guarda todas tus ideas",
        "Không giới hạn ghi chú — ghi bao nhiêu cũng được",
    ),
    "license.feature.unlimited.title": pack(
        "무제한 노트", "Notes illimitées", "Unbegrenzte Notizen", "Note illimitate",
        "Notas ilimitadas", "Notas ilimitadas", "Ghi chú không giới hạn",
    ),
    "license.footer.premium": pack(
        "프리미엄", "Premium", "Premium", "Premium", "Premium", "Premium", "Premium",
    ),
    "license.footer.unlocked": pack(
        "프리미엄 잠금 해제됨", "Premium débloqué", "Premium freigeschaltet", "Premium sbloccato",
        "Premium desbloqueado", "Premium desbloqueado", "Đã mở khoá Premium",
    ),
    "license.paper.buyEmphasis": pack(
        "일회 구매", "achat unique", "Einmalkauf", "acquisto una tantum",
        "compra única", "compra única", "mua một lần",
    ),
    "license.paper.buySuffix": pack(
        ", 구독 없음 · 무제한 · 영구",
        ", sans abonnement · illimité · pour toujours",
        ", kein Abo · unbegrenzt · für immer",
        ", senza abbonamento · illimitato · per sempre",
        ", sem assinatura · ilimitado · para sempre",
        ", sin suscripción · ilimitado · para siempre",
        ", không đăng ký · không giới hạn · vĩnh viễn",
    ),
    "license.paper.eyebrow": pack(
        "ReadSnap Premium", "ReadSnap Premium", "ReadSnap Premium", "ReadSnap Premium",
        "ReadSnap Premium", "ReadSnap Premium", "ReadSnap Premium",
    ),
    "license.paper.noSubscription": pack(
        "가족 공유 지원 · 구독 없음",
        "Partage familial pris en charge · Pas d’abonnements",
        "Familienfreigabe unterstützt · Keine Abos",
        "In famiglia supportato · Nessun abbonamento",
        "Compartilhamento Familiar compatível · Sem assinaturas",
        "En familia compatible · Sin suscripciones",
        "Hỗ trợ Chia sẻ gia đình · Không đăng ký",
    ),
    "license.paper.unlockSub": pack(
        "모든 기능 잠금 해제 · 일회 구매 · 영구",
        "Débloquez tout · Achat unique · Pour toujours",
        "Alles freischalten · Einmalkauf · Für immer",
        "Sblocca tutto · Acquisto una tantum · Per sempre",
        "Desbloqueie tudo · Compra única · Para sempre",
        "Desbloquea todo · Compra única · Para siempre",
        "Mở mọi tính năng · Mua một lần · Mãi mãi",
    ),
    "license.paper.unlockedSub": pack(
        "모든 기능 잠금 해제됨 · 일회 구매 · 영구",
        "Toutes les fonctions débloquées · Achat unique · Pour toujours",
        "Alle Funktionen freigeschaltet · Einmalkauf · Für immer",
        "Tutte le funzioni sbloccate · Acquisto una tantum · Per sempre",
        "Todos os recursos desbloqueados · Compra única · Para sempre",
        "Todas las funciones desbloqueadas · Compra única · Para siempre",
        "Đã mở mọi tính năng · Mua một lần · Mãi mãi",
    ),
    "license.paper.unlockedSubPurchased %@": pack(
        "잠금 해제됨 · %@에 구입", "Débloqué · Acheté le %@", "Freigeschaltet · Gekauft am %@",
        "Sbloccato · Acquistato il %@", "Desbloqueado · Comprado em %@",
        "Desbloqueado · Comprado el %@", "Đã mở khoá · Mua ngày %@",
    ),
    "license.paywall.buy %@": pack(
        "%@ · 일회 구매, 영구", "%@ · Achat unique, pour toujours", "%@ · Einmalkauf, für immer",
        "%@ · Acquisto una tantum, per sempre", "%@ · Compra única, para sempre",
        "%@ · Compra única, para siempre", "%@ · Mua một lần, mãi mãi",
    ),
    "license.paywall.family": pack(
        "가족 공유 지원 · 구독 없음",
        "Partage familial pris en charge · Pas d’abonnements",
        "Familienfreigabe unterstützt · Keine Abos",
        "In famiglia supportato · Nessun abbonamento",
        "Compartilhamento Familiar compatível · Sem assinaturas",
        "En familia compatible · Sin suscripciones",
        "Hỗ trợ Chia sẻ gia đình · Không đăng ký",
    ),
    "license.paywall.shareFree": pack(
        "단일 카드 공유는 계속 무료, 워터마크 없음",
        "Le partage d’une carte reste gratuit, sans filigrane",
        "Einzelkarte teilen bleibt kostenlos, ohne Wasserzeichen",
        "La condivisione di una carta resta gratis, senza filigrana",
        "Compartilhar um cartão continua grátis, sem marca d’água",
        "Compartir una tarjeta sigue gratis, sin marca de agua",
        "Chia sẻ một thẻ vẫn miễn phí, không watermark",
    ),
    "license.paywall.title": pack(
        "ReadSnap 프리미엄", "ReadSnap Premium", "ReadSnap Premium", "ReadSnap Premium",
        "ReadSnap Premium", "ReadSnap Premium", "ReadSnap Premium",
    ),
    "license.redeem": pack(
        "코드 사용", "Utiliser un code", "Code einlösen", "Riscatta codice",
        "Resgatar código", "Canjear código", "Đổi mã",
    ),
    "license.share.limit %lld": pack(
        "무료 플랜은 최대 %lld개까지. ReadSnap을 열어 프리미엄으로 업그레이드하세요.",
        "L’offre gratuite conserve jusqu’à %lld notes. Ouvrez ReadSnap pour passer à Premium.",
        "Free behält bis zu %lld Notizen. Öffnen Sie ReadSnap für Premium.",
        "Il piano gratuito tiene fino a %lld note. Apri ReadSnap per passare a Premium.",
        "O plano gratuito guarda até %lld notas. Abra o ReadSnap para ir de Premium.",
        "El plan gratis guarda hasta %lld notas. Abre ReadSnap para pasar a Premium.",
        "Gói miễn phí giữ tối đa %lld ghi chú. Mở ReadSnap để nâng cấp Premium.",
    ),
    "license.status.family": pack(
        "가족 공유", "Partage familial", "Familienfreigabe", "In famiglia",
        "Compartilhamento Familiar", "En familia", "Chia sẻ gia đình",
    ),
    "license.status.free.sub %lld": pack(
        "최대 %lld개 · 업그레이드 시 무제한",
        "Jusqu’à %lld notes · Illimité avec l’upgrade",
        "Bis zu %lld Notizen · Unbegrenzt nach Upgrade",
        "Fino a %lld note · Illimitate con l’upgrade",
        "Até %lld notas · Ilimitado com o upgrade",
        "Hasta %lld notas · Ilimitado al mejorar",
        "Tối đa %lld ghi chú · Không giới hạn khi nâng cấp",
    ),
    "license.status.free.title": pack(
        "무료 플랜", "Offre gratuite", "Free-Plan", "Piano gratuito",
        "Plano gratuito", "Plan gratis", "Gói miễn phí",
    ),
    "license.status.premium.sub": pack(
        "일회 구매 · 영구 소유", "Achat unique · À vous pour toujours",
        "Einmalkauf · Für immer Ihres", "Acquisto una tantum · Tuo per sempre",
        "Compra única · Seu para sempre", "Compra única · Tuyo para siempre",
        "Mua một lần · Của bạn mãi mãi",
    ),
    "license.status.premium.title": pack(
        "잠금 해제됨", "Débloqué", "Freigeschaltet", "Sbloccato",
        "Desbloqueado", "Desbloqueado", "Đã mở khoá",
    ),
    "license.status.purchased %@": pack(
        "%@에 구입", "Acheté le %@", "Gekauft am %@", "Acquistato il %@",
        "Comprado em %@", "Comprado el %@", "Mua ngày %@",
    ),
    "license.status.title": pack(
        "프리미엄", "Premium", "Premium", "Premium", "Premium", "Premium", "Premium",
    ),
    "license.status.trial.sub %lld": pack(
        "전체 기능 체험 %lld일 남음", "Essai complet : %lld j restants",
        "Voller Test: noch %lld Tage", "Prova completa: %lld giorni rimasti",
        "Teste completo: %lld dias restantes", "Prueba completa: %lld días restantes",
        "Dùng thử đủ tính năng: còn %lld ngày",
    ),
    "license.status.trial.title": pack(
        "체험 중", "Essai", "Testphase", "Prova", "Teste", "Prueba", "Dùng thử",
    ),
    "license.toast.redeemed": pack(
        "프로모션 코드가 적용되었습니다", "Code promo utilisé", "Angebotscode eingelöst",
        "Codice offerta riscattato", "Código de oferta resgatado", "Código de oferta canjeado",
        "Đã đổi mã ưu đãi",
    ),
    "license.toast.restored": pack(
        "구입이 복원되었습니다", "Achats restaurés", "Käufe wiederhergestellt",
        "Acquisti ripristinati", "Compras restauradas", "Compras restauradas",
        "Đã khôi phục mua hàng",
    ),
    "license.toast.unlocked": pack(
        "프리미엄 잠금 해제됨 🎉", "Premium débloqué 🎉", "Premium freigeschaltet 🎉",
        "Premium sbloccato 🎉", "Premium desbloqueado 🎉", "Premium desbloqueado 🎉",
        "Đã mở khoá Premium 🎉",
    ),
    "license.why.export": pack(
        "일괄 내보내기는 프리미엄 기능입니다. 단일 카드 공유는 무료이며 워터마크가 없습니다.",
        "L’export par lot est une fonction Premium. Le partage d’une carte reste gratuit, sans filigrane.",
        "Stapelexport ist eine Premium-Funktion. Einzelkarte teilen bleibt kostenlos, ohne Wasserzeichen.",
        "L’esportazione in blocco è Premium. La condivisione di una carta resta gratis, senza filigrana.",
        "A exportação em lote é Premium. Compartilhar um cartão continua grátis, sem marca d’água.",
        "La exportación por lotes es Premium. Compartir una tarjeta sigue gratis, sin marca de agua.",
        "Xuất hàng loạt là tính năng Premium. Chia sẻ một thẻ vẫn miễn phí, không watermark.",
    ),
    "license.why.freeLimit %lld": pack(
        "무료 플랜은 최대 %lld개까지. 업그레이드하면 무제한이며 기존 노트는 유지됩니다.",
        "L’offre gratuite conserve jusqu’à %lld notes. Passez à Premium pour l’illimité — vos notes restent.",
        "Free behält bis zu %lld Notizen. Mit Premium unbegrenzt — vorhandene Notizen bleiben.",
        "Il piano gratuito tiene fino a %lld note. Passa a Premium per l’illimitato — le note restano.",
        "O plano gratuito guarda até %lld notas. Vá de Premium para ilimitado — as notas ficam.",
        "El plan gratis guarda hasta %lld notas. Pasa a Premium para ilimitado — tus notas se conservan.",
        "Gói miễn phí giữ tối đa %lld ghi chú. Nâng cấp Premium để không giới hạn — ghi chú cũ vẫn còn.",
    ),
    "list.from %@": pack(
        "%@에서", "De %@", "Von %@", "Da %@", "De %@", "De %@", "Từ %@",
    ),
    "list.monthCount %lld": pack(
        "%lld개", "%lld notes", "%lld Notizen", "%lld note",
        "%lld notas", "%lld notas", "%lld ghi chú",
    ),
    "moreApps.app.framePicker.blurb": pack(
        "영상에서 최고의 한 프레임을 고르세요. 후보 프레임은 사진에 저장되어 직접 고를 수 있습니다.",
        "Choisissez la meilleure image d’une vidéo — les candidatures vont dans Photos pour que vous choisissiez.",
        "Wählen Sie das beste Einzelbild aus einem Video — Kandidaten landen in Fotos, Sie entscheiden.",
        "Scegli il fotogramma migliore da un video — i candidati vanno in Foto e scegli tu.",
        "Escolha o melhor frame de um vídeo — os candidatos vão para Fotos para você escolher.",
        "Elige el mejor fotograma de un vídeo — los candidatos se guardan en Fotos para que elijas.",
        "Chọn khung hình đẹp nhất từ video — các ứng viên lưu vào Ảnh để bạn tự chọn.",
    ),
    "moreApps.app.framePicker.name": pack(
        "프레임 픽커", "Frame Picker", "Frame Picker", "Frame Picker",
        "Frame Picker", "Frame Picker", "Frame Picker",
    ),
    "moreApps.app.framePicker.tag": pack(
        "영상 프레임", "Images vidéo", "Videobilder", "Fotogrammi",
        "Frames de vídeo", "Fotogramas", "Cắt khung hình",
    ),
    "moreApps.app.macroLens.blurb": pack(
        "거시·시장 통계만 — 사실만, 조언 없음.",
        "Stats macro et de marché uniquement — des faits, pas de conseils.",
        "Nur Makro- und Marktstatistik — Fakten, keine Tipps.",
        "Solo statistiche macro e di mercato — fatti, niente consigli.",
        "Só estatísticas macro e de mercado — fatos, sem conselhos.",
        "Solo estadísticas macro y de mercado — hechos, sin consejos.",
        "Chỉ số liệu vĩ mô và thị trường — sự thật, không tư vấn.",
    ),
    "moreApps.app.macroLens.name": pack(
        "매크로 나침반", "Macro Compass", "Macro Compass", "Macro Compass",
        "Macro Compass", "Macro Compass", "Macro Compass",
    ),
    "moreApps.app.macroLens.tag": pack(
        "데이터 조회", "Données", "Datenabruf", "Dati",
        "Consulta de dados", "Consulta de datos", "Tra cứu dữ liệu",
    ),
    "moreApps.eyebrow": pack(
        "ReadSnap Apps", "ReadSnap Apps", "ReadSnap Apps", "ReadSnap Apps",
        "ReadSnap Apps", "ReadSnap Apps", "ReadSnap Apps",
    ),
    "moreApps.footer": pack(
        "더 많은 앱", "Plus d’apps", "Weitere Apps", "Altre app",
        "Mais apps", "Más apps", "Thêm ứng dụng",
    ),
    "moreApps.note": pack(
        "무료 다운로드 · 카드를 탭하면 App Store로",
        "Téléchargement gratuit · Touchez une carte pour l’App Store",
        "Kostenlos laden · Tippen Sie eine Karte für den App Store",
        "Download gratuito · Tocca una scheda per l’App Store",
        "Download grátis · Toque num cartão para a App Store",
        "Descarga gratis · Toca una tarjeta para ir al App Store",
        "Tải miễn phí · Chạm thẻ để mở App Store",
    ),
    "moreApps.subtitle": pack(
        "같은 제작자의 작은 도구 — 의도적으로 덜.",
        "De petits outils du même créateur — moins, exprès.",
        "Kleine Tools vom selben Macher — bewusst weniger.",
        "Piccoli strumenti dello stesso creatore — meno, di proposito.",
        "Pequenas ferramentas do mesmo criador — menos, de propósito.",
        "Pequeñas herramientas del mismo creador — menos, a propósito.",
        "Công cụ nhỏ từ cùng người làm — cố ý làm ít hơn.",
    ),
    "moreApps.title": pack(
        "더 많은 앱", "Plus d’apps", "Weitere Apps", "Altre app",
        "Mais apps", "Más apps", "Thêm ứng dụng",
    ),
}

# Chinese UI keys (source language keys) — continue packing
ZH_KEYS = {
    "保存": pack("저장", "Enregistrer", "Sichern", "Salva", "Salvar", "Guardar", "Lưu"),
    "保存中…": pack("저장 중…", "Enregistrement…", "Wird gespeichert…", "Salvataggio…", "Salvando…", "Guardando…", "Đang lưu…"),
    "保存到 ReadSnap": pack(
        "ReadSnap에 저장", "Enregistrer dans ReadSnap", "In ReadSnap speichern",
        "Salva in ReadSnap", "Salvar no ReadSnap", "Guardar en ReadSnap", "Lưu vào ReadSnap",
    ),
    "全选": pack("모두 선택", "Tout sélectionner", "Alle auswählen", "Seleziona tutto", "Selecionar tudo", "Seleccionar todo", "Chọn tất cả"),
    "全部笔记": pack("모든 노트", "Toutes les notes", "Alle Notizen", "Tutte le note", "Todas as notas", "Todas las notas", "Tất cả ghi chú"),
    "共 %lld 条 · 全部本地保存": pack(
        "%lld개 · 모두 기기에 저장", "%lld notes · Enregistrées sur l’appareil",
        "%lld Notizen · Auf dem Gerät gespeichert", "%lld note · Salvate sul dispositivo",
        "%lld notas · Salvas no dispositivo", "%lld notas · Guardadas en el dispositivo",
        "%lld ghi chú · Lưu trên máy",
    ),
    "关闭": pack("닫기", "Fermer", "Schließen", "Chiudi", "Fechar", "Cerrar", "Đóng"),
    "写下此刻的想法…可用键盘麦克风听写": pack(
        "지금 생각을 적으세요… 키보드 받아쓰기도 가능",
        "Écrivez une pensée… ou utilisez la dictée du clavier",
        "Gedanken notieren… oder Tastaturdiktat nutzen",
        "Scrivi un pensiero… o usa la dettatura della tastiera",
        "Escreva um pensamento… ou use a ditação do teclado",
        "Escribe un pensamiento… o usa el dictado del teclado",
        "Viết suy nghĩ lúc này… hoặc dùng mic bàn phím",
    ),
    "写入共享容器失败：%@": pack(
        "공유 컨테이너 쓰기 실패: %@", "Échec d’écriture du conteneur partagé : %@",
        "Schreiben in den Shared Container fehlgeschlagen: %@",
        "Scrittura nel contenitore condiviso non riuscita: %@",
        "Falha ao gravar no contêiner compartilhado: %@",
        "Error al escribir en el contenedor compartido: %@",
        "Ghi vào vùng chia sẻ thất bại: %@",
    ),
    "分享卡片": pack("카드 공유", "Partager la carte", "Karte teilen", "Condividi carta", "Compartilhar cartão", "Compartir tarjeta", "Chia sẻ thẻ"),
    "删除": pack("삭제", "Supprimer", "Löschen", "Elimina", "Eliminar", "Eliminar", "Xóa"),
    "剪贴板": pack("클립보드", "Presse-papiers", "Zwischenablage", "Appunti", "Área de transferência", "Portapapeles", "Clipboard"),
    "原 文": pack("원 문", "Source", "Quelle", "Fonte", "Fonte", "Fuente", "Nguyên văn"),
    "原文/截图": pack("원문/스크린샷", "Source / Capture", "Quelle / Screenshot", "Fonte / Screenshot", "Fonte / Captura", "Fuente / Captura", "Nguyên văn / Ảnh chụp"),
    "取消": pack("취소", "Annuler", "Abbrechen", "Annulla", "Cancelar", "Cancelar", "Huỷ"),
    "备忘录": pack("메모", "Notes", "Notizen", "Note", "Notas", "Notas", "Ghi chú"),
    "好": pack("확인", "OK", "OK", "OK", "OK", "OK", "OK"),
    "完成": pack("완료", "OK", "Fertig", "Fine", "Concluído", "Listo", "Xong"),
    "导出": pack("내보내기", "Exporter", "Exportieren", "Esporta", "Exportar", "Exportar", "Xuất"),
    "导出失败": pack("내보내기 실패", "Échec de l’export", "Export fehlgeschlagen", "Esportazione non riuscita", "Falha na exportação", "Error al exportar", "Xuất thất bại"),
    "导出本条": pack("이 노트 내보내기", "Exporter la note", "Notiz exportieren", "Esporta nota", "Exportar nota", "Exportar nota", "Xuất ghi chú này"),
    "将整段保存为原文": pack(
        "전체 텍스트를 원문으로 저장", "Enregistrera tout le texte comme source",
        "Speichert den gesamten Text als Quelle", "Salverà l’intero testo come fonte",
        "Salvará o texto inteiro como fonte", "Guardará todo el texto como fuente",
        "Sẽ lưu cả đoạn làm nguyên văn",
    ),
    "展开全文": pack("펼치기", "Développer", "Erweitern", "Espandi", "Expandir", "Expandir", "Mở rộng"),
    "已选 %lld 条": pack(
        "%lld개 선택됨", "%lld sélectionnée(s)", "%lld ausgewählt", "%lld selezionate",
        "%lld selecionadas", "%lld seleccionadas", "Đã chọn %lld",
    ),
    "待补充想法": pack(
        "생각 추가", "Ajouter une pensée", "Gedanken hinzufügen", "Aggiungi un pensiero",
        "Adicionar um pensamento", "Añadir un pensamiento", "Thêm suy nghĩ",
    ),
    "想法：%@": pack("생각: %@", "Pensée : %@", "Gedanke: %@", "Pensiero: %@", "Pensamento: %@", "Pensamiento: %@", "Suy nghĩ: %@"),
    "想法：—": pack("생각: —", "Pensée : —", "Gedanke: —", "Pensiero: —", "Pensamento: —", "Pensamiento: —", "Suy nghĩ: —"),
    "我 的 想 法": pack("내 생 각", "Pensées", "Gedanken", "Pensieri", "Pensamentos", "Pensamientos", "Suy nghĩ"),
    "我 的 想 法 · %lld": pack(
        "내 생 각 · %lld", "Pensées · %lld", "Gedanken · %lld", "Pensieri · %lld",
        "Pensamentos · %lld", "Pensamientos · %lld", "Suy nghĩ · %lld",
    ),
    "我的想法": pack("내 생각", "Mes pensées", "Meine Gedanken", "I miei pensieri", "Meus pensamentos", "Mis pensamientos", "Suy nghĩ của tôi"),
    "截图": pack("스크린샷", "Capture d’écran", "Screenshot", "Screenshot", "Captura de tela", "Captura de pantalla", "Ảnh chụp"),
    "手动创建": pack("직접 작성", "Note manuelle", "Manuelle Notiz", "Nota manuale", "Nota manual", "Nota manual", "Ghi thủ công"),
    "打包导出": pack("묶어 내보내기", "Exporter", "Exportieren", "Esporta", "Exportar", "Exportar", "Xuất gói"),
    "打开预览.html": pack(
        "미리보기.html 열기", "Ouvrir Apercu.html", "Vorschau.html öffnen", "Apri Anteprima.html",
        "Abrir Previa.html", "Abrir VistaPrevia.html", "Mở XemTruoc.html",
    ),
    "技术支持": pack("지원", "Assistance", "Support", "Supporto", "Suporte", "Soporte", "Hỗ trợ"),
    "按时间": pack("날짜별", "Par date", "Nach Datum", "Per data", "Por data", "Por fecha", "Theo ngày"),
    "按时间范围选择": pack(
        "기간으로 선택", "Sélectionner par plage de dates", "Nach Zeitraum auswählen",
        "Seleziona per intervallo di date", "Selecionar por intervalo de datas",
        "Seleccionar por rango de fechas", "Chọn theo khoảng thời gian",
    ),
    "换行写想法…": pack(
        "줄바꿈으로 생각 쓰기…", "Nouvelle ligne pour une pensée…", "Neue Zeile für einen Gedanken…",
        "Nuova riga per un pensiero…", "Nova linha para um pensamento…", "Nueva línea para un pensamiento…",
        "Xuống dòng để viết suy nghĩ…",
    ),
    "收起原文": pack("원문 접기", "Réduire", "Einklappen", "Comprimi", "Recolher", "Contraer", "Thu gọn"),
    "教程": pack("튜토리얼", "Tutoriel", "Tutorial", "Tutorial", "Tutorial", "Tutorial", "Hướng dẫn"),
    "新增想法": pack("생각 추가", "Ajouter une pensée", "Gedanken hinzufügen", "Aggiungi pensiero", "Adicionar pensamento", "Añadir pensamiento", "Thêm suy nghĩ"),
    "新想法": pack("새 생각", "Nouvelle pensée", "Neuer Gedanke", "Nuovo pensiero", "Novo pensamento", "Nuevo pensamiento", "Suy nghĩ mới"),
    "时间：%@": pack("시간: %@", "Heure : %@", "Zeit: %@", "Ora: %@", "Hora: %@", "Hora: %@", "Thời gian: %@"),
    "暂不支持该类型的分享内容": pack(
        "이 공유 유형은 지원되지 않습니다", "Ce type de partage n’est pas pris en charge",
        "Dieser Freigabetyp wird nicht unterstützt", "Questo tipo di condivisione non è supportato",
        "Este tipo de compartilhamento não é suportado", "Este tipo de compartición no es compatible",
        "Không hỗ trợ loại nội dung chia sẻ này",
    ),
    "最近 7 天": pack("최근 7일", "7 derniers jours", "Letzte 7 Tage", "Ultimi 7 giorni", "Últimos 7 dias", "Últimos 7 días", "7 ngày gần đây"),
    "未命名": pack("제목 없음", "Sans titre", "Ohne Titel", "Senza titolo", "Sem título", "Sin título", "Chưa đặt tên"),
    "未识别到可用文字 · 可点截图查看原图": pack(
        "사용할 텍스트 없음 · 스크린샷을 탭하세요",
        "Aucun texte trouvé · Appuyez sur la capture",
        "Kein Text gefunden · Tippen Sie auf den Screenshot",
        "Nessun testo trovato · Tocca lo screenshot",
        "Nenhum texto encontrado · Toque na captura",
        "No se encontró texto · Toca la captura",
        "Không tìm thấy chữ · Chạm ảnh chụp",
    ),
    "未选择笔记": pack(
        "선택한 노트 없음", "Aucune note sélectionnée", "Keine Notizen ausgewählt",
        "Nessuna nota selezionata", "Nenhuma nota selecionada", "No hay notas seleccionadas",
        "Chưa chọn ghi chú",
    ),
    "本地识别 · 详情页可改": pack(
        "기기에서 인식 · 상세에서 편집 가능",
        "Sur l’appareil · Modifiable dans le détail",
        "Auf dem Gerät · Im Detail bearbeitbar",
        "Sul dispositivo · Modificabile nel dettaglio",
        "No dispositivo · Editável nos detalhes",
        "En el dispositivo · Editable en el detalle",
        "Trên máy · Sửa được ở chi tiết",
    ),
    "本月": pack("이번 달", "Ce mois-ci", "Dieser Monat", "Questo mese", "Este mês", "Este mes", "Tháng này"),
    "来源：%@": pack("출처: %@", "Source : %@", "Quelle: %@", "Fonte: %@", "Fonte: %@", "Fuente: %@", "Nguồn: %@"),
    "来自 %@ 的截图": pack(
        "%@의 스크린샷", "Capture de %@", "Screenshot von %@", "Screenshot da %@",
        "Captura de %@", "Captura de %@", "Ảnh chụp từ %@",
    ),
    "来自 %@ 的选中文本": pack(
        "%@의 선택 텍스트", "Texte de %@", "Text von %@", "Testo da %@",
        "Texto de %@", "Texto de %@", "Văn bản từ %@",
    ),
    "来自剪贴板": pack(
        "클립보드에서", "Depuis le presse-papiers", "Aus der Zwischenablage",
        "Dagli appunti", "Da área de transferência", "Del portapapeles", "Từ clipboard",
    ),
    "标签（默认 #剪贴板）": pack(
        "태그 (기본 #클립보드)", "Tag (par défaut #Presse-papiers)", "Tag (Standard #Zwischenablage)",
        "Tag (predefinito #Appunti)", "Tag (padrão #Área de transferência)", "Etiqueta (predet. #Portapapeles)",
        "Thẻ (mặc định #Clipboard)",
    ),
    "标签（默认 #随手记）": pack(
        "태그 (기본 #빠른 메모)", "Tag (par défaut #Note rapide)", "Tag (Standard #Kurznotiz)",
        "Tag (predefinito #Nota rapida)", "Tag (padrão #Nota rápida)", "Etiqueta (predet. #Nota rápida)",
        "Thẻ (mặc định #Ghi nhanh)",
    ),
    "标签：%@": pack("태그: %@", "Tags : %@", "Tags: %@", "Tag: %@", "Tags: %@", "Etiquetas: %@", "Thẻ: %@"),
    "标签：%@ · 时间：%@": pack(
        "태그: %@ · 시간: %@", "Tags : %@ · Heure : %@", "Tags: %@ · Zeit: %@",
        "Tag: %@ · Ora: %@", "Tags: %@ · Hora: %@", "Etiquetas: %@ · Hora: %@",
        "Thẻ: %@ · Thời gian: %@",
    ),
    "标题": pack("제목", "Titre", "Titel", "Titolo", "Título", "Título", "Tiêu đề"),
    "标题：": pack("제목: ", "Titre : ", "Titel: ", "Titolo: ", "Título: ", "Título: ", "Tiêu đề: "),
    "标题：%@": pack("제목: %@", "Titre : %@", "Titel: %@", "Titolo: %@", "Título: %@", "Título: %@", "Tiêu đề: %@"),
    "标题：%@ · 全文进原文": pack(
        "제목: %@ · 전문을 원문으로", "Titre : %@ · Texte entier comme source",
        "Titel: %@ · Gesamter Text als Quelle", "Titolo: %@ · Testo intero come fonte",
        "Título: %@ · Texto completo como fonte", "Título: %@ · Texto completo como fuente",
        "Tiêu đề: %@ · Toàn văn vào nguyên văn",
    ),
    "标题：—": pack("제목: —", "Titre : —", "Titel: —", "Titolo: —", "Título: —", "Título: —", "Tiêu đề: —"),
    "标题：— · 想法：—": pack(
        "제목: — · 생각: —", "Titre : — · Pensée : —", "Titel: — · Gedanke: —",
        "Titolo: — · Pensiero: —", "Título: — · Pensamento: —", "Título: — · Pensamiento: —",
        "Tiêu đề: — · Suy nghĩ: —",
    ),
    "没有可保存的内容": pack(
        "저장할 내용 없음", "Rien à enregistrer", "Nichts zu speichern", "Niente da salvare",
        "Nada para salvar", "Nada que guardar", "Không có gì để lưu",
    ),
    "清除": pack("지우기", "Effacer", "Löschen", "Cancella", "Limpar", "Borrar", "Xoá"),
    "点击编辑": pack("탭하여 편집", "Appuyer pour modifier", "Tippen zum Bearbeiten", "Tocca per modificare", "Toque para editar", "Toca para editar", "Chạm để sửa"),
    "秒记书摘": pack("ReadSnap", "ReadSnap", "ReadSnap", "ReadSnap", "ReadSnap", "ReadSnap", "ReadSnap"),
    "粘贴的原文": pack(
        "붙여넣은 발췌", "Extrait collé", "Eingefügter Auszug", "Estratto incollato",
        "Trecho colado", "Extracto pegado", "Đoạn dán vào",
    ),
    "纯图片": pack("이미지만", "Image seule", "Nur Bild", "Solo immagine", "Somente imagem", "Solo imagen", "Chỉ ảnh"),
    "纯文本": pack("일반 텍스트", "Texte brut", "Nur Text", "Testo semplice", "Texto simples", "Texto sin formato", "Văn bản thuần"),
    "给截图起个名": pack(
        "스크린샷 이름 짓기", "Nommer cette capture", "Screenshot benennen",
        "Dai un nome allo screenshot", "Nomear esta captura", "Nombra esta captura",
        "Đặt tên ảnh chụp này",
    ),
    "给这段文字起个名": pack(
        "이 발췌에 이름 짓기", "Nommer cet extrait", "Diesen Auszug benennen",
        "Dai un nome a questo estratto", "Nomear este trecho", "Nombra este extracto",
        "Đặt tên đoạn trích này",
    ),
    "还没有想法。点下方「新增想法」，写一句或说一句。": pack(
        "아직 생각이 없습니다. 아래에서 「생각 추가」를 눌러 쓰거나 말해 보세요.",
        "Pas encore de pensée. Touchez « Ajouter une pensée » ci-dessous pour en écrire ou en dire une.",
        "Noch keine Gedanken. Tippen Sie unten auf „Gedanken hinzufügen“, um einen zu schreiben oder zu sprechen.",
        "Nessun pensiero ancora. Tocca « Aggiungi pensiero » qui sotto per scriverne o dirne uno.",
        "Ainda sem pensamentos. Toque em « Adicionar pensamento » abaixo para escrever ou falar um.",
        "Aún no hay pensamientos. Toca « Añadir pensamiento » abajo para escribir o decir uno.",
        "Chưa có suy nghĩ. Chạm « Thêm suy nghĩ » bên dưới để viết hoặc nói một câu.",
    ),
    "这是可直接查看截图的预览页。同目录（或压缩包内）的 notes.md + images/ 可用于导入笔记软件。": pack(
        "스크린샷을 바로 볼 수 있는 미리보기입니다. 같은 폴더(또는 zip)의 notes.md + images/ 를 노트 앱으로 가져올 수 있습니다.",
        "Page d’aperçu avec captures. notes.md et images/ dans le même dossier (ou zip) peuvent être importés dans une app de notes.",
        "Vorschauseite mit Screenshots. notes.md und images/ im selben Ordner (oder Zip) können in Notiz-Apps importiert werden.",
        "Pagina di anteprima con screenshot. notes.md e images/ nella stessa cartella (o zip) si possono importare in app per note.",
        "Página de prévia com capturas. notes.md e images/ na mesma pasta (ou zip) podem ser importados em apps de notas.",
        "Página de vista previa con capturas. notes.md e images/ en la misma carpeta (o zip) se pueden importar en apps de notas.",
        "Trang xem trước có ảnh chụp. notes.md và images/ cùng thư mục (hoặc zip) có thể nhập vào app ghi chú.",
    ),
    "这条书摘已被删除": pack(
        "이 노트는 삭제되었습니다", "Cette note a été supprimée", "Diese Notiz wurde gelöscht",
        "Questa nota è stata eliminata", "Esta nota foi excluída", "Esta nota se eliminó",
        "Ghi chú này đã bị xoá",
    ),
    "选中后自动勾选该范围内的笔记，可以再手动加减": pack(
        "해당 범위의 노트가 선택됩니다. 직접 조정할 수 있습니다.",
        "Les notes de cette plage sont sélectionnées ; vous pouvez ajuster manuellement.",
        "Notizen in diesem Zeitraum werden ausgewählt; Sie können manuell anpassen.",
        "Le note in questo intervallo sono selezionate; puoi regolare manualmente.",
        "As notas neste intervalo são selecionadas; você pode ajustar manualmente.",
        "Las notas de este rango se seleccionan; puedes ajustarlas manualmente.",
        "Các ghi chú trong khoảng được chọn; bạn có thể chỉnh tay.",
    ),
    "选中文本": pack("선택한 텍스트", "Texte sélectionné", "Ausgewählter Text", "Testo selezionato", "Texto selecionado", "Texto seleccionado", "Văn bản đã chọn"),
    "选择": pack("선택", "Sélectionner", "Auswählen", "Seleziona", "Selecionar", "Seleccionar", "Chọn"),
    "键盘输入 · %@": pack(
        "키보드 입력 · %@", "Saisi · %@", "Getippt · %@", "Digitato · %@",
        "Digitado · %@", "Escrito · %@", "Gõ phím · %@",
    ),
    "长图": pack("긴 이미지", "Image longue", "Langes Bild", "Immagine lunga", "Imagem longa", "Imagen larga", "Ảnh dài"),
    "随手记": pack("빠른 메모", "Note rapide", "Kurznotiz", "Nota rapida", "Nota rápida", "Nota rápida", "Ghi nhanh"),
    "随手记一笔": pack(
        "빠른 한 줄", "Note rapide", "Kurze Notiz", "Nota al volo",
        "Nota rápida", "Nota al vuelo", "Ghi một nét",
    ),
    "隐私政策": pack(
        "개인정보 처리방침", "Confidentialité", "Datenschutz", "Privacy",
        "Privacidade", "Privacidad", "Quyền riêng tư",
    ),
    "（已选 %lld 条）": pack(
        "(%lld개 선택됨)", "(%lld sélectionnée(s))", "(%lld ausgewählt)", "(%lld selezionate)",
        "(%lld selecionadas)", "(%lld seleccionadas)", "(Đã chọn %lld)",
    ),
    "（无文字）": pack("(텍스트 없음)", "(Pas de texte)", "(Kein Text)", "(Nessun testo)", "(Sem texto)", "(Sin texto)", "(Không có chữ)"),
    "（暂无想法）": pack(
        "(아직 생각 없음)", "(Pas encore de pensée)", "(Noch keine Gedanken)",
        "(Nessun pensiero ancora)", "(Ainda sem pensamentos)", "(Aún sin pensamientos)",
        "(Chưa có suy nghĩ)",
    ),
}

T.update(ZH_KEYS)


def hant_from_hans(text: str) -> str:
    # Taiwan-oriented traditional
    return zhconv.convert(text, "zh-tw")


def merge_catalog(path: Path) -> tuple[int, int]:
    data = json.loads(path.read_text())
    added = 0
    missing = []
    for key, entry in data["strings"].items():
        locs = entry.setdefault("localizations", {})
        en = (locs.get("en") or {}).get("stringUnit", {}).get("value")
        zh = (locs.get("zh-Hans") or {}).get("stringUnit", {}).get("value")
        if en is None and zh is None:
            continue

        # zh-Hant
        if "zh-Hant" not in locs:
            src = zh if zh is not None else en
            locs["zh-Hant"] = U(hant_from_hans(src))
            added += 1

        curated = T.get(key)
        if curated is None:
            # Fallback: keep English for missing curated keys
            for lang in LANGS:
                if lang == "zh-Hant":
                    continue
                if lang not in locs:
                    locs[lang] = U(en if en is not None else zh)
                    added += 1
                    missing.append(key)
            continue

        for lang in LANGS:
            if lang == "zh-Hant":
                continue
            if lang not in locs:
                locs[lang] = U(curated[lang])
                added += 1

    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
    return added, len(set(missing))


def main() -> None:
    # sanity: every key in main should be in T or get EN fallback
    main = json.loads((ROOT / "ReadSnap" / "Localizable.xcstrings").read_text())
    keys = [
        k
        for k, v in main["strings"].items()
        if (v.get("localizations") or {}).get("en") or (v.get("localizations") or {}).get("zh-Hans")
    ]
    not_in_t = [k for k in keys if k not in T]
    print(f"catalog keys with en/zh: {len(keys)}; curated: {len(T)}; fallback-to-EN: {len(not_in_t)}")
    if not_in_t:
        print("fallback keys:", not_in_t)

    for path in CATALOGS:
        added, miss = merge_catalog(path)
        print(f"{path.name}: +{added} string units (fallback keys touched: {miss})")


if __name__ == "__main__":
    main()
