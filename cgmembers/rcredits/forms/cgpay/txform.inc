<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

require_once __DIR__ . '/tx.inc';
include_once R_ROOT . '/forms/api.inc';
include_once R_ROOT . '/forms/tx.inc';


/**
 * /cgpay/tx-form: what node's Pay and Charge form needs to know about the account it acts for.
 *   body: {ssid, intent: pay|charge}
 *   200 {mayPay, mayCharge, hasCats, sponsored, nonmemberOk, earliest, isell, cats}
 *     mayPay, mayCharge: as the menu's Pay and Charge (an insider org may charge only through an admin, as on PHP's form)
 *     hasCats: its transactions get a category; sponsored: it is a fiscally sponsored account
 *     cats: [{id, name}], the categories to choose one from for this intent (none when no choice is needed)
 *     nonmemberOk: it may record payments with non-members (admins); isell: its list of descriptions
 *     earliest: the earliest date (Y-m-d) a payment may have, for an admin who may date one earlier (see txEarliest); else NULL (today)
 *   401 {error: bad-session}
 */
function cgpayTxForm() {
  if (($in = appIn()) === FALSE) return;
  if (!appWho($in)) return;
  global $mya;
  $hasCats = (bool) r\hasCats($mya->uid);
  $nonmemberOk = (bool) $mya->admNonmemberTx;
  $isell = array_values(array_filter(array_map('trim', explode("\n", $mya->selling ?: ''))));
  $cats = []; foreach (txCats(nni($in, 'intent') != 'charge') as $id => $name) $cats[] = compact('id', 'name');
  return exitJson([
    'mayPay' => r\access('buy ok'),
    'mayCharge' => r\access('sell ok') and (!$hasCats or $nonmemberOk),
    'hasCats' => $hasCats,
    'sponsored' => (bool) $mya->sponsored,
    'earliest' => $mya->admEditTx ? date('Y-m-d', txEarliest()) : NULL,
  ] + compact('nonmemberOk', 'isell', 'cats'), X_OK);
}
