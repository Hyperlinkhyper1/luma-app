An existing checkout app uses this JavaScript function. Prices are integer
cents and the inputs are nonnegative integers. The returned fields are public
and must stay the same.

function quote(subtotal, discount, shipping) {
  const net = subtotal - discount;                         // L1
  const shippingFee = net > 5000 ? 0 : shipping;           // L2
  return { net, shippingFee, total: net + shippingFee };
}

Bug report: a discount can make the merchandise total negative, and orders
at exactly 5000 cents after discounts should qualify for free shipping.
Return keys L1 and L2, each containing the replacement expression to the
right of the equals sign, with no trailing semicolon. Use Math.max with zero
to clamp the merchandise total, and compare net against 5000 using >=.
Include a short explanation under notes.
Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \u003c.
