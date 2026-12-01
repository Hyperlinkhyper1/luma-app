# Rewords the AI Detector's watermark strings: invisible characters no longer
# claim Claude authorship. Edits ARB values and the generated localizations
# in place, preserving everything else in the files.
import json, re, sys, io
root = sys.argv[1]
V = {
 'en': dict(
  aiDetectorTriggerWatermarkFound="Hidden characters found",
  aiDetectorHighlightClaudeWatermark="Hidden character",
  aiDetectorTriggerNoWatermark="No hidden signature",
  aiDetectorWatermarkMatch="Signature match",
  aiDetectorNoWatermarkExplanation="No invisible characters and no self-reference to Claude. That is not a clean bill of health: plenty of generated text carries no signature at all, so the style checks below still do the work.",
  aiDetectorVerdictHiddenCharacters="Contains hidden characters",
  aiDetectorWatermarkExplanation=("The text carries {count, plural, =1{one invisible character} other{{count} invisible characters}} that take up no space on screen. A keyboard does not type them, so they were pasted in from somewhere: an AI tool, a \"humanizer\", a web page or a word processor. That makes the text worth a closer look, but it does not say who wrote it, so the verdict names no author.",
   ("one invisible character", "{count} invisible characters",
    "The text carries ", " that take up no space on screen. A keyboard does not type them, so they were pasted in from somewhere: an AI tool, a \"humanizer\", a web page or a word processor. That makes the text worth a closer look, but it does not say who wrote it, so the verdict names no author."))),
 'nl': dict(
  aiDetectorTriggerWatermarkFound="Verborgen tekens gevonden",
  aiDetectorHighlightClaudeWatermark="Verborgen teken",
  aiDetectorTriggerNoWatermark="Geen verborgen handtekening",
  aiDetectorWatermarkMatch="Handtekening gevonden",
  aiDetectorNoWatermarkExplanation="Geen onzichtbare tekens en geen verwijzing naar Claude als auteur. Dat bewijst niet dat de tekst door een mens is geschreven: veel AI-tekst heeft helemaal geen handtekening, dus de stijlcontroles blijven van belang.",
  aiDetectorVerdictHiddenCharacters="Bevat verborgen tekens",
  aiDetectorWatermarkExplanation=("De tekst bevat {count, plural, =1{één onzichtbaar teken} other{{count} onzichtbare tekens}} die geen ruimte innemen op het scherm. Je typt ze niet met een toetsenbord, dus ze zijn ergens vandaan geplakt: een AI-tool, een \"humanizer\", een webpagina of een tekstverwerker. Dat is reden om beter te kijken, maar het zegt niet wie de tekst schreef, dus het oordeel noemt geen auteur.",
   ("één onzichtbaar teken", "{count} onzichtbare tekens", "De tekst bevat ", " die geen ruimte innemen op het scherm. Je typt ze niet met een toetsenbord, dus ze zijn ergens vandaan geplakt: een AI-tool, een \"humanizer\", een webpagina of een tekstverwerker. Dat is reden om beter te kijken, maar het zegt niet wie de tekst schreef, dus het oordeel noemt geen auteur."))),
 'fr': dict(
  aiDetectorTriggerWatermarkFound="Caractères cachés détectés",
  aiDetectorHighlightClaudeWatermark="Caractère caché",
  aiDetectorTriggerNoWatermark="Aucune signature cachée",
  aiDetectorWatermarkMatch="Signature détectée",
  aiDetectorNoWatermarkExplanation="Aucun caractère invisible et aucune mention de Claude comme auteur. Cela ne prouve rien : beaucoup de textes générés ne portent aucune signature, les contrôles de style ci-dessous restent donc déterminants.",
  aiDetectorVerdictHiddenCharacters="Contient des caractères cachés",
  aiDetectorWatermarkExplanation=("Le texte contient {count, plural, =1{un caractère invisible} other{{count} caractères invisibles}} qui n’occupent aucune place à l’écran. Un clavier ne les tape pas : ils ont été collés depuis un outil d’IA, un « humaniseur », une page web ou un traitement de texte. Cela justifie un examen plus attentif, mais ne dit pas qui a écrit le texte, donc le verdict ne nomme aucun auteur.",
   ("un caractère invisible", "{count} caractères invisibles", "Le texte contient ", " qui n’occupent aucune place à l’écran. Un clavier ne les tape pas : ils ont été collés depuis un outil d’IA, un « humaniseur », une page web ou un traitement de texte. Cela justifie un examen plus attentif, mais ne dit pas qui a écrit le texte, donc le verdict ne nomme aucun auteur."))),
 'es': dict(
  aiDetectorTriggerWatermarkFound="Caracteres ocultos encontrados",
  aiDetectorHighlightClaudeWatermark="Carácter oculto",
  aiDetectorTriggerNoWatermark="Sin firma oculta",
  aiDetectorWatermarkMatch="Firma detectada",
  aiDetectorNoWatermarkExplanation="No hay caracteres invisibles ni referencias a Claude como autor. Eso no prueba nada: mucho texto generado no lleva ninguna firma, así que las comprobaciones de estilo siguen siendo las que cuentan.",
  aiDetectorVerdictHiddenCharacters="Contiene caracteres ocultos",
  aiDetectorWatermarkExplanation=("El texto contiene {count, plural, =1{un carácter invisible} other{{count} caracteres invisibles}} que no ocupan espacio en pantalla. Un teclado no los escribe, así que se pegaron desde algún sitio: una herramienta de IA, un «humanizador», una página web o un procesador de textos. Merece una revisión más atenta, pero no indica quién lo escribió, así que el veredicto no nombra a ningún autor.",
   ("un carácter invisible", "{count} caracteres invisibles", "El texto contiene ", " que no ocupan espacio en pantalla. Un teclado no los escribe, así que se pegaron desde algún sitio: una herramienta de IA, un «humanizador», una página web o un procesador de textos. Merece una revisión más atenta, pero no indica quién lo escribió, así que el veredicto no nombra a ningún autor."))),
 'zh': dict(
  aiDetectorTriggerWatermarkFound="发现隐藏字符",
  aiDetectorHighlightClaudeWatermark="隐藏字符",
  aiDetectorTriggerNoWatermark="没有隐藏签名",
  aiDetectorWatermarkMatch="匹配签名",
  aiDetectorNoWatermarkExplanation="没有不可见字符，也没有自称 Claude 的内容。这并不能证明是人写的：很多 AI 生成的文本根本没有签名，所以下面的风格检查仍然是关键。",
  aiDetectorVerdictHiddenCharacters="包含隐藏字符",
  aiDetectorWatermarkExplanation=("文本中含有{count, plural, =1{ 1 个不可见字符} other{ {count} 个不可见字符}}，它们在屏幕上不占空间。键盘打不出这些字符，所以它们是从别处粘贴进来的：AI 工具、“改写”工具、网页或文字处理软件。这值得仔细检查，但并不能说明作者是谁，因此结论不点名任何作者。",
   (" 1 个不可见字符", " {count} 个不可见字符", "文本中含有", "，它们在屏幕上不占空间。键盘打不出这些字符，所以它们是从别处粘贴进来的：AI 工具、“改写”工具、网页或文字处理软件。这值得仔细检查，但并不能说明作者是谁，因此结论不点名任何作者。"))),
}
def jstr(s): return json.dumps(s, ensure_ascii=False)
def dq(s):  # dart single-quoted literal body
    return s.replace('\\','\\\\').replace("'", "\\'").replace('$','\\$')
for lang, vals in V.items():
    # ---- ARB
    p = f'{root}/lib/l10n/app_{lang}.arb'
    raw = open(p, 'rb').read().decode('utf-8'); nl = '\r\n' if '\r\n' in raw else '\n'
    json.loads(raw)
    for k, v in vals.items():
        v = v[0] if isinstance(v, tuple) else v
        pat = re.compile(r'^(\s*)"' + k + r'": "(?:[^"\\]|\\.)*"(,?)\s*$', re.M)
        if k == 'aiDetectorVerdictHiddenCharacters':
            if '"aiDetectorVerdictHiddenCharacters"' in raw: raw = pat.sub(lambda m: f'{m.group(1)}"{k}": {jstr(v)}{m.group(2)}', raw); continue
            anchor = re.compile(r'^(\s*)"aiDetectorVerdictGeneratedClaude": "(?:[^"\\]|\\.)*",\s*$', re.M)
            m = anchor.search(raw); assert m, (lang, 'anchor')
            raw = raw[:m.end()] + f'{nl}{m.group(1)}"{k}": {jstr(v)},' + raw[m.end():]
            continue
        raw, n = pat.subn(lambda m: f'{m.group(1)}"{k}": {jstr(v)}{m.group(2)}', raw)
        assert n == 1, (lang, k, n)
    json.loads(raw)
    open(p, 'wb').write(raw.encode('utf-8'))
    # ---- generated
    g = f'{root}/lib/l10n/app_localizations_{lang}.dart'
    src = open(g, 'rb').read().decode('utf-8'); gnl = '\r\n' if '\r\n' in src else '\n'
    for k, v in vals.items():
        if k == 'aiDetectorWatermarkExplanation':
            one, other, pre, post = v[1]
            m = re.search(r'String aiDetectorWatermarkExplanation\(int count\) \{.*?\n  \}', src, re.S)
            assert m, (lang, 'plural fn')
            fn = (f"String aiDetectorWatermarkExplanation(int count) {{{gnl}"
                  f"    String _temp0 = intl.Intl.pluralLogic({gnl}"
                  f"      count,{gnl}      locale: localeName,{gnl}"
                  f"      other: '{dq(other).replace('{count}', '$count')}',{gnl}"
                  f"      one: '{dq(one)}',{gnl}    );{gnl}"
                  f"    return '{dq(pre)}$_temp0{dq(post)}';{gnl}  }}")
            # keep =1 semantics as generated by gen-l10n ('one' for =1 is close enough until regen)
            src = src[:m.start()] + fn + src[m.end():]
            continue
        if k == 'aiDetectorVerdictHiddenCharacters':
            if 'aiDetectorVerdictHiddenCharacters' in src: continue
            m = re.search(r"  String get aiDetectorVerdictGeneratedClaude =>\s*'(?:[^'\\]|\\.)*';\r?\n", src)
            assert m, (lang, 'gen anchor')
            add = f"{gnl}  @override{gnl}  String get aiDetectorVerdictHiddenCharacters => '{dq(v)}';{gnl}"
            src = src[:m.end()] + add + src[m.end():]
            continue
        pat = re.compile(r"(String get " + k + r" =>\s*)'(?:[^'\\]|\\.)*';")
        src, n = pat.subn(lambda m: m.group(1) + "'" + dq(v) + "';", src)
        assert n == 1, (lang, 'gen', k, n)
    open(g, 'wb').write(src.encode('utf-8'))
# ---- abstract
a = f'{root}/lib/l10n/app_localizations.dart'
src = open(a, 'rb').read().decode('utf-8'); anl = '\r\n' if '\r\n' in src else '\n'
if 'aiDetectorVerdictHiddenCharacters' not in src:
    m = re.search(r'  String get aiDetectorVerdictGeneratedClaude;\r?\n', src); assert m
    add = (f"{anl}  /// No description provided for @aiDetectorVerdictHiddenCharacters.{anl}  ///{anl}"
           f"  /// In en, this message translates to:{anl}  /// **'Contains hidden characters'**{anl}"
           f"  String get aiDetectorVerdictHiddenCharacters;{anl}")
    src = src[:m.end()] + add + src[m.end():]
    open(a, 'wb').write(src.encode('utf-8'))
print('ok')
