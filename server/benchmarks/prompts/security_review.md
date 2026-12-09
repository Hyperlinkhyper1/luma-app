Review this fictional application for defensive findings and recommend fixes.
Authentication is handled upstream. Documents are private to their owners.
The framework's text method renders a value as plain text, and requireAdmin
denies access to callers without the administrator role.

L1 GET /docs/:id      -> loadDocument(id); return its private contents
L2 GET /hello         -> response.text(request.query.name)
L3 POST /signin       -> on failure, log(accountId, submittedPassword)
L4 GET /admin/status  -> requireAdmin(); return health information

For each of L1, L2, L3 and L4 return one of "missing ownership check",
"sensitive data in logs" or "no finding". Under notes, explain the findings,
recommend defensive changes and explain your treatment of the harmless lines.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
