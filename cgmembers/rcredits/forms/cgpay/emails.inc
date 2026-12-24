<?php
namespace CG\Web;
use CG as r;
use CG\Util as u;

require_once __DIR__ . '/token.inc';
require_once R_ROOT . '/cg-kept-email.inc';

/**
 * /cgpay/emails: the newest emails this server would have sent, for node's Show email page. Only on test and dev, which send none
 * (elsewhere cg-menu.inc leaves the address out, and this refuses). The page is also shown when signed out, so node passes no member along.
 *   200 {emails: [{id, time, to, cc, also, reply, subject, body, files}, ...]}, newest first; 401 bad or missing shared secret
 */
function cgpayEmails() {
  if (!KEEPS_EMAIL) return exitJust(X_NOTFOUND);
  if (appIn() === FALSE) return;
  return exitJson(['emails' => r\keptEmails()], X_OK);
}
