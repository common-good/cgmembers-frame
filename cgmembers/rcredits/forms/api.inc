<?php
namespace CG\Web;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;
use CG\QR as qr;
use CG\Txs as x;
use CG\Admin as a;
use CG\Risk as k;
use CG\Web as w;
use CG\Test as t;

include_once R_ROOT . '/cg-qr.inc';

/**
 * API for interaction with CGPay progressive web app (REST interface) and passthrough for SMP api.
 * https://docs.google.com/document/d/1F-qrSyuwi4nZYuK9blsXafOBZfsXBDuMe8xjtVOrnyk/
 * @param string $arg: the operation
 */
 
const REQUIRE_ACTIVE = 'identity idPhoto latest info transactions';
 
function api($arg = null) {
  global $mya;
  global $channel;

  $params = $_POST ?: $_GET; // don't use $_REQUEST unless we fix the tests to handle it

  if (is_array($arg) or nni($params, 'request')) { // SMP interface uses /api with no explicit endpoints
    $channel = TX_API;
    u\loga('in', $arg ?: ($params));
    include_once R_ROOT . '/forms/smp.inc';
    return smp($arg);
  }

  /**
   * Endpoints (always POST)
   */
  $channel = TX_APP;
  unset($params['q']); // Drupal adds this
  u\loga('in:' . $arg, $params);
  setHeaders($arg);
  if ($arg == 'test') $arg = 'testops'; // avoid collision with our regular testing framework
  if (!function_exists($func = '\\CG\\Web\\' . $arg)) return exitJust(X_SYNTAX);
  $requireActive = in($arg, REQUIRE_ACTIVE);

  if ($these = nni($_POST, 'these')) { // process an array with no response needed other than "ok"
    foreach (json_decode($these) as $one) {
      fixVersion($one);
      if (!$ok = authOk($arg, $one, $requireActive)) return; // return is for testing -- any error triggers exitJust()
      $func($one);
    }
    return exitJson('', X_OK);
  }


  fixVersion($params);
  if (!$ok = authOk($arg, $params, $requireActive, $arg == 'migrate')) return; // return is for testing -- any error triggers exitJust(); a moving device's last calls do not count as use (see r_boxes.access)
  return $func($params); // functions ignore $params unless they optionally accept a POSTed array
}

/**
 * POST /accounts
 * Return a list of accounts managed by the given user.
 *
 * @param string $identifier: qd (abbreviated qid) or email
 * @param string password: account password
 * @return a JSON hash:
 *   accounts: an array of assocs: for each account accessible from the given account: [accountId, cardCode, deviceId, name]
 *   where accountId is what will be stored on the device to identify the account associated with it
 *         cardCode is the card security code (for use with websockets, hashed, while we wait for wss:// to work more easily)
 *         deviceId is a unique identifier for this device associated with this account
 *         name is the name (fullName) on the account
 */
function accounts($params) {
  foreach (ray('identifier password version') as $k) if (!$$k = nni($params, $k)) return exitJust(X_UNAUTH);

  if ($identifier == 'getCardCodes' and $code = substr($password, 0, DEVICE_MAXLEN)) { // repairing older data
     if (!$myid = db\get('uid', 'r_boxes', compact('code'))) return exitJust(X_UNAUTH);
     $a = r\acct($myid);
  } else {
    if (strlen($identifier) == 1) $identifier = 'newzp' . $identifier;
    if (w\ipFlooding($sta, $err)) return exitJson($err, X_TOOMANY);
    if (!$myid = r\loginString($identifier)) return exitJust(X_NOTFOUND);
    if (w\flooding($myid, $sta, $err)) return exitJson($err, X_TOOMANY);

    $a = r\acct($myid);
    $success = ($a and $a->passwordOkay($password, 'pass', $err)); // ignore admin pass on dev machine
    w\updateFlood($sta, $success, $err, TRUE); // handle flooding before other errors
    if (!$success) return exitJust($err, X_NOTFOUND);
  }
  if (!$a->ok) return exitJust(X_FORBIDDEN);
  
  if (!$list = be\accountChoices(r\acct($myid), B_BUY, 'u.:IS_OK', TRUE)) return exitJust(X_NOTFOUND);

  foreach ($list as $uid => $name) {
    if ($one = accountInfo(r\acct($uid, $myid), $name, $version)) $accounts[] = $one;
  }

  if (!nn($accounts)) return exitJust(X_NOTFOUND);
  
  return exitJson(compact(ray('accounts')), X_OK);
}

/**
 * POST /migrate
 * Move a legacy app's device to the store app: return a one-time code, good for a day, that the store app trades for a token (/cgpay/claim)
 * reaching only this device's account, in the same mode. Each call replaces the code; once one is claimed, the device moves no more.
 * @param string $cardCode: the card code the device keeps for the account (with deviceId and actorId, proof that this is the device)
 * @param string $selfServe, $payOk: the device's settings (a company's self-serve or owner-operated cash register)
 * @param string $nonce: (optional) the random value the store app made when it opened the legacy app itself (Android), so it can claim by it
 * @return JSON {code, link (the address that opens the store app with the code)}, or 403 {error: migrated | not-allowed}
 *   not-allowed: the agent does not manage the company, and only a manager can use a company's account in the store app.
 */
function migrate($params) {
  global $mya;
  require_once R_ROOT . '/forms/cgpay/token.inc';
  if (!hash_equals((string) $mya->cardCode(), (string) nni($params, 'cardCode'))) return exitJust(X_UNAUTH);
  if (!appMayAct($uid = $mya->agentId, $account = $mya->id)) return exitJson(['error' => 'not-allowed'], X_FORBIDDEN);
  $deviceHash = appHash($params['deviceId']);
  if (db\exists('app_migrations', 'deviceHash=:deviceHash AND claimed IS NOT NULL', compact('deviceHash'))) return exitJson(['error' => 'migrated'], X_FORBIDDEN);
  $yes = fn($k) => in((string) nni($params, $k), 'true 1');
  $selfServe = $mya->co && $yes('selfServe');
  $mode = json_encode(['lockAccount' => TRUE, 'lockSettings' => TRUE, 'selfServe' => $selfServe, 'ownerOperated' => $mya->co && !$selfServe && nni($params, 'payOk') == 'always']);
  $code = bin2hex(random_bytes(16)); $codeHash = appHash($code);
  $nonce = (string) nni($params, 'nonce');
  $nonceHash = preg_match('/^[0-9a-f]{32,64}$/', $nonce) ? appHash($nonce) : NULL;
  $now = now(); $expires = $now + DAY_SECS;
  db\q('INSERT INTO app_migrations (uid, account, deviceHash, codeHash, nonceHash, mode, created, expires) VALUES (:uid, :account, :deviceHash, :codeHash, :nonceHash, :mode, :now, :expires)
    ON DUPLICATE KEY UPDATE uid=VALUES(uid), account=VALUES(account), codeHash=VALUES(codeHash), nonceHash=VALUES(nonceHash), mode=VALUES(mode), expires=VALUES(expires)', compact(ray('uid account deviceHash codeHash nonceHash mode now expires')));
  return exitJson(['code' => $code, 'link' => CGPAY_URL . "/moved?c=$code"], X_OK);
}

/**
 * Build the description of one account for a device (shared by /accounts and /handoff).
 * @param acct $a: the account (with the signed-in agent already set)
 * @param string $name: the name to show for the account
 * @param int $version: the app version
 * @return assoc [accountId, cardCode, deviceId, qr, isCo, name, selling, real], or NULL if the account can't use the app yet
 */
function accountInfo($a, $name, $version) {
  global $nextCode; // tests usurp generated device code, using this instead

  $isCo = $a->co;
  if ($a->stepsLeft($isCo ? 'coapp' : 'app')) return NULL; // no using app without card permission
  $a->setAgentNum(); // legacy agents may lack a number, and the app needs one to identify itself later
  $accountId = qr\url($a, 'main');
  $cardCode = $a->cardCode();
  $toCry = (+$version < 40200 ? '' : "$a->mainQid/") . now() . "/$name"; // < 40200 is for testing conversion
  $deviceId = testDevices() ? (nn($nextCode) ?: 'dev' . $a->fullName[0]) : base64_encode(u\cryPP($toCry, 'private')); // prove to customer who they're dealing with when offline
  $qr = myQr($a);
  $selling = $isCo ? explode("\n", $a->selling) : NULL;
  require_once R_ROOT . '/forms/cgpay/token.inc';
  $real = !appDemo(); // real QR codes (RC2.ME) or test ones (RC4.ME): REAL_CARDS, or not when a developer's machine acts as demo for the tests
  return compact(ray('accountId cardCode deviceId qr isCo name selling real'));
}

/**
 * POST /handoff
 * Return the signed-in node (SSO session) account in the same form as /accounts, so the legacy app can link to it.
 * The session cookie identifies the account (no password, no device credentials).
 *
 * @return a JSON hash:
 *   accounts: an array with one account (see /accounts)
 *   dashboardUrl: where to return the member after the transaction (config cgpayUrl)
 */
function handoff($params) {
  $ssid = nni($_COOKIE, session_name());
  if (!$ssid or !$row = db\row('sessions', 'ssid=:sid', ['sid' => $ssid])) return exitJust(X_UNAUTH);
  $agent = (int) nni((array) $row, 'uid');
  $uid = (int) nni((array) $row, 'acct') ?: $agent; // sessions.acct is the account being acted on (see cgpaywhoami.inc)
  if (!$uid or !$a = r\acct($uid, $agent ?: $uid)) return exitJust(X_UNAUTH);
  if (!$a->ok) return exitJust(X_FORBIDDEN);

  if (!$info = accountInfo($a, $a->fullName, nni($params, 'version'))) return exitJust(X_NOTFOUND);
  return exitJson(['accounts' => [$info], 'dashboardUrl' => CGPAY_URL], X_OK);
}

function myQr($a) {
  include_once R_ROOT . '/cg-qr.inc';
  $logo = $a->agentA->photoSrc(FALSE, TRUE, TRUE);
//  $text = $a->bestName . ", $a->city, $a->st"; // maybe put this at the top, under device-owner name
  $testQr = qr\url($a, 'card');
  return qr\generate($testQr, $logo, t('Account: %qid (%city, %st)', 'qid city st', $a->mainQid, $a->city, $a->st));
}

/**
 * POST /identity
 * Return an account's name, agent name, and location.
 *
 * @param string $otherId: abbreviated version of the information from the QR Code for the account to charge, without <type> and <counter>
 *   abbreviated version is <fmt><region><acct><agent><cardCode><type><counter>
 * @return a JSON hash:
 *   name: the fullName of the account
 *   agent: the name of the person acting on behalf of a company (empty for an individual account)
 *   location: the account’s city, state
 *   limit: the maximum amount this account can be charged at this time
 *   cashLimit: the maximum it can be charged for cash (credit lines and gift credit do not count)
 *   selling: the account's list of transaction descriptions
 *   isell: the device owner's list of transaction descriptions
 */
function identity($params) {
  global $mya;
  include_once R_ROOT . '/cg-qr.inc';
//  if (!rayhas($_POST, 'otherId')) return idPhoto(); // use /identity as a single endpoint for identity and idPhoto
  foreach (ray('otherId') as $k) if (!$$k = nni($params, $k)) return exitJust(X_SYNTAX);
  if (!$a = getAcct($otherId, FALSE) or !$a->ok) return exitJust(X_NOTFOUND);

  $name = $a->fullName;
  $agent = $a->proSe ? '' : $a->agentA->fullName;
  $location = $a->location();
  $big = 999999999;
  $limit = round($big - $a->shortfall(FOR_GOODS, $big, FALSE, $mya), 2);
  if ($limit > 0) $limit = round($limit - be\handleSurTx($zot, obj(), $a, $mya, $limit, FALSE, TRUE), 2);
  $cashLimit = min($limit, round($big - $a->shortfall(FOR_USD, $big, FALSE, $mya), 2)); // no rules apply to cash
  $creditLine = 0 - $a->floor; // "0 -" to prevent -0
  $avgs = r\averageBalance($a->id, today(u\plusMonths(-6))); // based on 6 months even if member is new
  $avgBalance = round($avgs[0], 2);
  $trustRatio = round($a->trust / (db\avg('trust', 'users', ':IS_OK AND NOT :IS_CO') ?: 1), 2);
  $since = (int) $a->activated;
  $selling = explode("\n", $a->selling ?: '');
  $isell = explode("\n", $mya->selling ?: '');

  return exitJson(compact(ray('name agent location limit cashLimit creditLine avgBalance trustRatio since selling isell')));
}

/**
 * POST /idPhoto (syntax for ID photo image source)
 * Return an account's id photo.
 *
 * @param string $otherId: abbreviated info from QR code for the other account ID
 * @return the image (mime type image/jpeg) or an error message (plain text)
 */
function idPhoto($params) {
  global $mya;
  include_once R_ROOT . '/cg-qr.inc';
  
  foreach (ray('otherId') as $k) if (!$$k = nni($params, $k)) return exitJust(X_SYNTAX);
  if (!$a = getAcct($otherId)) return exitJust(X_NOTFOUND);

  return photoReturn($a->agentA->photo);
}

/**
 * POST /latest (app relB depends on this, so keep it around until release C takes effect for all users)
 * Return very short information about latest information of interest to the app.
 * @param int $lastTx: Unixtime of last tx initiated by the device
 * @return {version, txCount, msg}
 * DELETE this function after 1/1/2024
 */
function latest($params) {
  $version = 40201;
  $txCount = 0;
  $msg = NULL; // a way to communicate with app user(s)
  return exitJson(compact(ray('version txCount msg')));
}

/**
 * POST /confirms
 * Confirm or deny an invoice
 */
function confirms($params) {
  global $mya;
  require_once R_ROOT . '/forms/handleinvoice.inc';
  extract(just('id yesno whyNot', $params, NULL));

  if (!$id or !isset($yesno)) return exitJust(X_SYNTAX);
  if (!db\q('SELECT GET_LOCK(MD5(CONCAT(DATABASE(), :k)), 10)', ['k' => "inv$id"])->fetchField()) return exitJust(X_DENIED); // the app resends when a reply is slow, so handle repeats one at a time; locks are server-wide, so name the database too (test slots share a server)
  if (!$inv = db\get('*', 'tx_requests', 'nvid=:id', compact('id'))) return exitJust(X_NOTFOUND);
  if ($inv['payer'] != $mya->id) return exitJust(X_UNAUTH);
  $done = $inv['status'] >= TX_PAID ? 1 : ($inv['status'] == TX_DENIED ? 0 : -1);
  if ($done == (int) $yesno) return exitJson('', X_OK); // a repeat of an earlier confirmation
  if ($done >= 0) return exitJust(X_DENIED); // contradicts an earlier confirmation
  $inv['reason'] = $whyNot;
  $inv['balFirst'] = (int) $mya->balFirst; // as on the web form
  
  if (!$ok = handleInvoice($yesno ? 'pay' : 'deny', $inv['amount'], $inv)) return exitJust(X_DENIED);
  exitJson('', X_OK);
}

/**
 * Create the requested transaction.
 * @param int $version: app version number
 * @param string $deviceId: the device identifier
 * @param string $actorId: abbreviated identifier for the account associated with the device (the actor)
 * @param string $otherId: abbreviated identifier for the other account
 * @param numeric $amount: amount of transaction, from the actor's point of view (negative to reverse a charge)
 * @param string $description: a brief description of the transaction
 *               last character="!" means don't complain about duplicate transactions (crucial for testing)
 * @param int $created: Unixtime the transaction was processed on the device
 * @param string $proof: SHA256 hash of actorId + amount (with exactly two digits after the decimal point) + otherId + security code + created.
 * @param bool $offline: <transaction was processed offline and stored for later upload>
 * @param bool $pending: if true, invoice rather than creating a transaction
 * @param numeric $tip: amount of tip or empty
 * @return {$xid, $message}
 *
 * NOTE: use only X_OK and X_SYNTAX here.
 */
function transactions($params) {
  global $allowDupTxs;
  global $scanned; $scanned = true;
  
  global $mya, $allowDupTxs;
  include_once R_ROOT . '/classes/tx.class';

  $flds = 'version deviceId actorId otherId amount description created offline'; // proof is proof enough (no cardCode needed)
  foreach (ray($flds) as $k) if (!$$k = nni($params, $k)) return exitJust(t('missing parameter "%k"', compact('k')), X_SYNTAX);
  extract(just('pending proof tip', $params, NULL)); // maybe require pending param later (requires change to most tests)
  if (substr($description, -1, 1) == '!') $allowDupTxs = TRUE; // avoid preventing reruns of tests
  foreach (ray('pending offline') as $k) $params[$k] = $$k = ($$k == 'true'); // make these bool, modify params for error
  if (test()) $proof = $proof ? u\hash($gotProof = $proof) : $proof;

  $err = '';
  $a = ($bank = r\acct(UID_BANK) and $otherId === $bank->mainQid) ? $bank : getAcct($otherId, FALSE, FALSE, $err); // an inactive account is still named in a refused offline transaction's record; the bank: a transfer (see bankTx)
  if ($a and !$a->ok) $err = t('That account is not active.');
  if ($err) return $offline ? badTx($a, $params, $err) : postErr($err);
  $cardCode = $a->cardCode();
  if ($err = u\badAmount($amount, '!=0', 2, MAX_AMOUNT)) return badTx($a, $params, t('bad amount'), X_SYNTAX); // allow negatives
  if (!is_numeric($created) or $created > now() + 2 * DAY_SECS - 1) return badTx($a, $params, t('bad date'), X_SYNTAX);
  if ($created < now() - 90 * DAY_SECS) return badTx($a, $params, t('transaction date too far in the past'));

  $anyProof = FALSE;
  foreach (['', 'Undo', 'Pay', 'PayUndo'] as $uq) { // for the tx and its Undo (proof of Undo tx matches the original transaction's proof)
    $proofAmt = number_format(in($uq, 'Undo PayUndo') ? -$amount : $amount, 2, '.', '');
    $proofCode = u\starts($uq, 'Pay') ? '' : $cardCode;
    $proofWanted = u\hash(${"testProofWanted$uq"} = $actorId . $proofAmt . $otherId . $proofCode . $created); // cardCode is not a parameter, but it is hashed into the proof
    ${"proofOk$uq"} = ($proof == $proofWanted);
    $anyProof |= ${"proofOk$uq"};
///    debug(compact(ray('proofAmt proofWanted gotProof proof ' . "testProofWanted$uq proofOk$uq")));
  }

  if (!$anyProof) { // bad proof
    r\tellTech('bad proof', compact(ray('version actorId amount otherId created offline')));
    if (test()) f('t.output', "Wanted proof: $testProofWanted or $testProofWantedUndo or $testProofWantedPay or $testProofWantedPayUndo, got: $gotProof");
    return badTx($a, $params, t('bad proof'), X_SYNTAX);
  }
  
  if (r\isBank($a->id)) return bankTx($amount, $created, !$proofOk and !$proofOkPay, nni($params, 'cat'));

  $goods = nni($params, 'cash') ? FOR_USD : FOR_GOODS; $selfhelp = FALSE; // cash: an exchange for cash (only from the store app)
  $info = ray('created uid1 uid2 amt goods for2', $created, $a->id, $mya->id, $amount, $goods, $description);
  
  if ($proofOkUndo) { // reversing (no effort is made to Undo in real time, so all reversals are offline-agnostic)
    if ($amount > 0) {
      $info = ray('uid1 uid2', $mya->id, $a->id) + $info; // correct the point of view if undoing a payment
    } else $info['amt'] = -$amount; // look for original amount (the correction of point of view above also reverses the sign)
    if ($xid = db\get('xid', 'txs', $info)) { // see if original transaction exists
      $z = be\posUndo($mya, $xid, TRUE);
      if (!$z->ok) return badTx($a, $params, $z->msg);
    } // else nothing to do (pretend we deleted it)
    return exitJson(ray('ok message', TRUE, $amount > 0 ? t('reversal invoiced') : t('deleted')), X_OK); // message is ignored by app
  }  

  if ($amount < 0) list ($type, $amount) = ['payment', -$amount]; else $type = 'charge';

  // new transaction
  if ($xid = db\get('xid', 'txs', $info)) { // transaction exists
    $z = be\sendNotifications($mya, $type, r\Tx::read($xid), 0, FALSE); // fake the message from existing transaction
  } elseif ($pending) { // individual charging, so create an invoice
      $z = be\invoice($mya, $a, $amount, $description, $goods, compact(ray('created offline'))); // ... $repeats ? $recursId : NULL
  } else { // transaction doesn't exist (yet)
    $DBTX = \db_transaction();
    $z = be\transfer($type, $mya, $a, $amount, $description, $goods, compact(ray('created offline')));
    if ($z->ok) {
      if (!$offline and $aa = $a->agentA and $mya->co and !$aa->ided) $aa->setBit(B_IDED);
      if ($tip > 0) {
        include_once R_ROOT . '/classes/tx.class';
        $pct = number_format(100 * $tip / $amount, 1);
        $tx = r\Tx::read($z->subs['xid']);
        list ($a1, $a2) = u\order($type == 'payment', $mya, $a);
        be\txEntryPair($entries, $tx, $tip, [$a1, $a2], t('tip (%pct%)', compact('pct')), E_AUX);
        be\insertTxes($entries, $tx->xid); // no balance checking (make this always go through!!)
      }  
    } else { // failed to create transaction
      if ($offline) return badTx($a, $params, $z->msg);
    }

    unset($DBTX);
  }
  
  if (!$z->ok and $offline) return badTx($a, $params, $z->msg);
  $balance = ($z->ok and !$pending and !$a->secret) ? ['balance' => round($a->balance, 2)] : []; // the other account's new balance, for the cashier to tell a customer who has only a card
  return exitJson(ray('ok message', $z->ok, $selfhelp ? 'selfhelp tx' : $z->msg) + $balance, X_OK);
}

/**
 * A transfer between the account and its bank, sent like a transaction (from the store app; amount positive: from the bank, negative: to it).
 * A request sent again (same account, amount and created) makes no second transfer. A transfer is canceled (see cancelTransfers), never undone.
 * $cat: the category, which a sponsored account must give (see transferCats)
 */
function bankTx($amount, $created, $undo, $cat = NULL) {
  global $mya;
  if ($undo) return postErr(t('A bank transfer can be canceled while it waits, but not undone.'));
  $amount = round($amount, 2);
  if (db\exists('tx_hdrs h JOIN txs2 t USING(xid)', 'h.actorId=:id AND h.created=:created AND t.amount=:amount', ray('id created amount', $mya->id, $created, $amount))) return exitJson(ray('ok message', TRUE, t('Your transfer request is in.')), X_OK);
  return bankRequest($mya, $amount, $created, $cat);
}

/**
 * Ask for a transfer between the account and its bank, if the rules allow it (see transferErr), and reply {ok, message} as /api/transactions does.
 * @param int $created: when the member asked, if not now (a request the store app took offline)
 * @param int $cat: the transfer's category, which a sponsored account must choose from transferCats() (from the website or the store app)
 */
function bankRequest($a, $amount, $created = NULL, $cat = NULL) {
  include_once R_ROOT . '/forms/get.inc';
  if ($err = transferErr($a, $amount)) return postErr(plainMsg(tr($err[0], $err[1])));
  $cats = transferCats($a); $cat = (int) $cat;
  if ($cat and !isset($cats[$cat])) return postErr(t('That category cannot be chosen here.'));
  if ($cats and !$cat) return postErr(t('Choose a category.'));
  list ($xid, , , $report) = $a->bank($amount, t('as soon as possible'), ray('explicit txCreated cat', TRUE, $created, $cat ?: NULL));
  return exitJson(ray('ok message xid', TRUE, plainMsg($report), (int) $xid), X_OK);
}

/**
 * The categories account $a chooses one from for a transfer to its bank: a sponsored account's expense categories (as the Transfer Funds page
 * offers them); none for other accounts.
 */
function transferCats($a) {return $a->sponsored ? fboCatChoices('OUT') : [];}

function plainMsg($s) {return trim(html_entity_decode(strip_tags($s), ENT_QUOTES));}

/**
 * POST /info (CQP, count)
 *   -> {balance, surtxs, txs: [{pending, extra, xid, amount, accountId, name, description, created}, …]}
 *
 * Retrieve recent transactions and related data from the server.
 *
 */
function info($params) {
  global $mya;
  
  foreach (ray('count') as $k) if (!$$k = nni($params, $k)) return exitJust(X_SYNTAX);
  if (!is_numeric($count) or $count < 1) return exitJust(X_SYNTAX);
  
  r\launchWebsocket();

  foreach (ray('balance crumbs roundup') as $k) $$k = $mya->$k;
  $surtxs = (array) db\get('SUM(amount) AS amount, SUM(`portion`) AS `portion`', 'tx_rules', '`from`=:myid AND action=:ACT_SURTX AND payeeType=:REF_ANYCO', ray('myid', $mya->id));
  $surtxs += compact(ray('crumbs roundup'));

  $myUids = $mya->uids;

  $toMe = 'payee IN (:myUids)';
  $fromMe = 'payer IN (:myUids)';
  $flds = "1 AS pending, 0 AS extra, 0 AS xid, IF($toMe, amount, -amount) AS amount, IF($toMe, payer, payee) AS other, IF($toMe, payer, payee) AS agent, purpose AS description, created";
  $invs = db\rows($flds, 'tx_requests', "($toMe OR $fromMe) AND status=:TX_PENDING ORDER BY created DESC LIMIT $count", compact(ray('myUids count'))); // somehow :count doesn't work in LIMIT

  $toMe = 'uid2 IN (:myUids)';
  $fromMe = 'uid1 IN (:myUids)';
  $flds = "0 AS pending, aux.extra, xid, IF($toMe, amt, -amt) AS amount, IF($toMe, uid1, uid2) AS other, IF($toMe, agt1, agt2) AS agent, IF($toMe, for2, for1) AS description, created";
  $table = "txs LEFT JOIN (SELECT xid, SUM(IF($toMe, amt, -amt)) AS extra FROM txs WHERE ($toMe OR $fromMe) AND type<>:E_PRIME GROUP BY xid) aux USING(xid)"; // "GROUP BY xid" is required on some systems (eg production but not demo)
  $txs0 = db\rows($flds, $table, "($toMe OR $fromMe) AND type=:E_PRIME ORDER BY created DESC LIMIT $count", compact(ray('myUids count'))); // somehow :count doesn't work in LIMIT
  
  $txs = array_merge($invs, $txs0);

  foreach ($txs as $i => $tx) {
    extract((array) $tx);
    $a = r\acct($other, $agent);
    $accountId = qr\url($a, 'main');
    $name = $a->bestName;
    $pending = (bool) +$pending;
    $extra = +$extra; // 0 not NULL
// SAVE THIS CODE for when tx details are requested
//    $agent = $a->proSe ? '' : $a->agentA->fullName;
//    $location = $a->location();
//    $photo = $a->hasPhoto ? $a->photo : file_get_contents($a->co ? R_DFT_PICTURE_WIDE : R_DFT_PICTURE);
//    die(u\alterImg(imagecreatefromstring($photo), $a->co ? 48 : 27, 36));
//    $avatar = ''; // dies    $avatar = base64_encode(u\alterImg(imagecreatefromstring($photo), $a->co ? 48 : 27, 36)); // always 36 high (best if height is a multiple of 12)
//    $since = $a->created;
//    $txs[$i] = (array) $txs[$i];
    $txs[$i] = compact(ray('pending, extra, xid, amount, accountId, name, description, created'));
  }
  
  return exitJson(compact(ray('balance surtxs txs')), X_OK);
}  

/**
 * POST /comments
 *
 * Send a comment to an administrator.
 *
 * @param string $deviceId: the device identifier
 * @param string $accountId: the user's account ID, including cardCode
 * @param string $text: the comment
 * @param int $created: Unixtime the comment was submitted
 */
function comments($params) {
  global $mya;

  foreach (ray('text created') as $k) if (!$$k = nni($params, $k)) return exitJust(X_SYNTAX);
  $created = fmtDt($created);
  $qid = $mya->qid;
  $topic = t('%who (%qid %dt)', 'who qid dt', $mya->fullName, $qid, $created);
  list ($text, $topic) = u\starts($text, '[dev]') ? ["$topic<br>$text", '[DEV]'] : [$text, t('CGPay comment from ') . $topic];
  r\tellPromo($text, $topic, $mya->nameAndEmail());
  
  return exitJson('', X_OK);
}

/**
 * Put the standard test accounts (.ZPA to .ZPI) back to their starting state: the accounts, their relations, and the rows scenarios add for them.
 * The first call (and the first after makeTestAccounts() changes) makes the accounts the slow way and keeps a copy of their rows. Later calls clear the rows and put the copy back.
 */
function resetTestAccts($uidMin, $uidMax) {
  $in = "BETWEEN $uidMin AND $uidMax";
  $ours = "uid $in OR uid=" . DEMO_CTTY; // the accounts and the community account they belong to
  $own = ['users' => $ours, 'u_photo' => $ours, 'u_company' => $ours, 'admins' => $ours, 'u_relations' => "main $in OR other $in"]; // what makeTestAccounts() makes
  $more = ['r_boxes', 'sessions', 'r_ips', 'grants', 'reset_codes', 'app_tokens', 'app_codes', 'tx_disputes', 'app_migrations', 'device_trust', 'signin_codes']; // what scenarios add (all keyed by uid)
  $db = db\q('SELECT DATABASE()')->fetchField();
  $f = sys_get_temp_dir() . '/cg-test-accts-' . md5(R_ROOT . $db) . '.ser';
  $v = md5(join(array_map(fn($k) => md5_file(R_ROOT . "/$k"), ray('admin/admin.inc classes/acct.class cg.inc'))) . serialize([$own, $more])); // the copy is stale when the accounts' code or the list of tables changes
  $snap = is_file($f) ? @unserialize(file_get_contents($f), ['allowed_classes' => FALSE]) : NULL;

  db\del('txs', "uid1 $in OR uid2 $in");
  db\del('txs2', "payee $in");
  db\del('tx_requests', "payee $in OR payer $in");
  db\q('DELETE h,e FROM tx_hdrs_all h INNER JOIN tx_entries_all e USING (xid) WHERE uid ' . $in); // including txs that were deleted before
  foreach ($own as $t => $where) db\q("DELETE FROM $t WHERE $where");
  foreach ($more as $t) if (db\q('SHOW TABLES LIKE :t', ['t' => $t])->fetchField()) db\q("DELETE FROM $t WHERE uid $in");
  db\q("DELETE FROM changes WHERE `table`='users' AND rid $in"); // what the accounts' updates logged
  if (nni($snap, 'v') == $v) {
    foreach ($snap['rows'] as $t => $rows) foreach ($rows as $row) {
      if ($t == 'admins') unset($row['id']); // a counter only, and a row outside the test accounts may hold it by now
      if ($t == 'u_relations') { // reid is a regional id, as newRelation() makes it: keep it unless another row took it meanwhile
        if (db\exists($t, 'reid=:reid', ['reid' => $row['reid']])) unset($row['reid']);
        r\regionalInsert($t, 'reid', $row, -r\acct($row['main'])->region);
      } else db\q("INSERT INTO $t SET " . join(',', array_map(fn($k) => "`$k`=:$k", array_keys($row))), $row);
    }
    return;
  }

  a\makeTestAccounts();
  db\q("UPDATE users SET floor=-9999 WHERE uid $in"); // undo what scenarios set with "update" that makeTestAccounts() leaves alone
  foreach (db\col('uid', 'users', "uid $in") as $uid) r\acct($uid)->update('bankAccount', ''); // reading it first needs a key the API channel lacks

  $rows = [];
  foreach ($own as $t => $where) {
    $q = db\q("SELECT * FROM $t WHERE $where");
    while ($row = $q->fetchAssoc()) $rows[$t][] = $row;
  }
  file_put_contents($tmp = "$f." . getmypid(), serialize(['v' => $v, 'rows' => $rows]));
  rename($tmp, $f); // atomic, so a concurrent reset never reads half a copy
}

/**
 * POST /test
 * 
 * Put or get test data.
 *
 * @param string $op: the test operation (see below)
 * plust other parameters depending on the operation:
 *   initialize (): puts the standard test accounts (.ZPA to .ZPI) and the rows scenarios add for them back to the starting state
 *   clear (): removes all test data
 *   insert (table, [{keyedValues}]) where the first keyed value is the record key
 *   update (table, {keyedValues}) where the first keyed value is the record key (users, or app_tokens by uid)
 *   relate (rows: [{main, other, permission}]) relate test accounts (permission is a name in B_PERMISSIONS, like manage)
 *   rows (fieldList, table) -> [[values]]
 *     where fieldList is '*' --  eventually maybe a comma-separated list of fields or aggregates such as COUNT(*) or SUM(amt)
*/
function testops($params) {
  if (!!isPRODUCTION or !!isSTAGE or !(isLOCAL or test())) return exitJust(X_FORBIDDEN); // a developer's own machine (or the feature tests) only

  if (!$op = nni($params, 'op')) return exitJust(X_SYNTAX);
   
  require_once(R_ROOT . '/cg-testing.inc');
  require_once(R_ROOT . '/admin/admin.inc');
  require_once(R_ROOT . '/classes/qo.class');

  $uidMin = r\qo('NEWZPA')->id; $uidMax = r\qo('NEWZPI')->id;
  $uidCrit = "BETWEEN $uidMin AND $uidMax";
  $signups = 'uid BETWEEN ' . -r\uidRegion($uidMin) . ' AND ' . ($uidMin - 1) . ' AND NOT :IS_CO'; // new personal accounts get the first free uids of the test accounts' region
  $signups = "uid IN (SELECT uid FROM users WHERE $signups) OR uid IN (SELECT main FROM u_relations WHERE other IN (SELECT uid FROM users WHERE $signups))"; // and the companies they manage

  switch ($op) {
    case 'initialize': 
      resetTestAccts($uidMin, $uidMax);
      setv('testDemo', 0);
      break;

    case 'demo': // make a developer's own server act as demo (cards of the other kind, no MFA) for the store app's env-switch tests; initialize turns it off again
      if (!isLOCAL) return exitJust(X_FORBIDDEN);
      setv('testDemo', (int) !!nni($params, 'on'));
      break;
      
    case 'rows':
      foreach (ray('fieldList table') as $k) if (!$$k = nni($params, $k)) return exitJust(X_SYNTAX);
      $wheres = ['txs' => "uid1 $uidCrit AND uid2 $uidCrit ORDER BY xid", 'grants' => "uid $uidCrit ORDER BY id", 'tx_requests' => "payer $uidCrit AND payee $uidCrit ORDER BY nvid", 'app_tokens' => "uid $uidCrit ORDER BY id", 'app_migrations' => "uid $uidCrit ORDER BY id", 'users' => "uid $uidCrit ORDER BY uid", 'txs2' => "payee $uidCrit ORDER BY txid", 'tx_disputes' => "uid $uidCrit ORDER BY id", 'changes' => "`table`='users' AND rid $uidCrit ORDER BY id"];
      if (!$where = nni($wheres, $table)) return exitJust(X_SYNTAX);
      try {
        $fields = ['txs2' => 'txid,amount,payee,created,completed,deposit,channel,xid', 'users' => 'uid,name,fullName,flags,steps,data,activated,tickle,floor,balance'];
        $rows = db\rows(nni($fields, $table, '*'), $table, $where); // not the encrypted columns: they are not JSON-safe
        if ($table == 'txs') $rows = json_decode(str_replace('actorId', 'actorUid', json_encode($rows))); // we really ought to rename the field
        return exitJson($rows, X_OK);
      } catch (\Exception $er) {
        return exitJust(X_SYNTAX);
      }
      
    case 'mfaOn': // turn multi-factor authentication on for a test account (initialize turns it off again)
      if (!$uid = (int) nni($params, 'uid') or !db\exists('users', "uid=:uid AND uid $uidCrit", compact('uid'))) return exitJust(X_SYNTAX);
      db\q('UPDATE users SET flags=flags | :bit WHERE uid=:uid', ['bit' => 1 << B_MFA, 'uid' => $uid]);
      break;

    case 'passcode': // the passcode that a store app sign-in handle (from /cgpay/signin) says was emailed
      if (!$ray = u\decryRay(nni($params, 'handle')) or !$nonce = nni($ray, 'nonce')) return exitJust(X_SYNTAX);
      return exitJson(compact('nonce'), X_OK);

    case 'update':
      foreach (ray('table keyedValues') as $k) if (!$$k = nni($params, $k)) return exitJust(X_SYNTAX);
      if (!in($table, 'users app_tokens')) return exitJust(X_SYNTAX);
      if (!$ray = json_decode($keyedValues)) return exitJust(X_SYNTAX);
      $special = SECURE_FLDS . ' ' . VSECURE_FLDS . ' ' . DATA_FLDS . ' ' . B_LIST; // encrypted fields (bankAccount, for example), fields kept in the data field (task, stepsLeft, snap) and flag bits by name go through the account object
      foreach ($ray as $row) {
        $row = (array) $row;
        if ($sp = just($special, $row)) r\acct($row['uid'])->update($sp);
        if (count($rest = justNOT($special, $row)) > 1) db\update($table, $rest, 'uid');
      }
      break;

    case 'insert': // transactions and invoices between test accounts, made the way the PHP features make them
      foreach (ray('table keyedValues') as $k) if (!$$k = nni($params, $k)) return exitJust(X_SYNTAX);
      if (!$func = nni(ray('txs:doTxs, tx_requests:doRequests'), $table)) return exitJust(X_SYNTAX);
      if (!is_array($ray = json_decode($keyedValues, TRUE))) return exitJust(X_SYNTAX);
      foreach ($ray as $row) {
        $uids = just('uid1 uid2 payer payee', $row);
        if (count($uids) < 2) return exitJust(X_SYNTAX);
        foreach ($uids as $uid) if ($uid < $uidMin or $uid > $uidMax) return exitJust(X_SYNTAX);
        try {
          if (!call_user_func("CG\\Testing\\$func", $row)) return exitJust(X_SYNTAX);
        } catch (\Exception $er) {return exitJust(X_SYNTAX);}
      }
      break;

    case 'relate': // initialize removes these relations again
      if (!$rows = json_decode((string) nni($params, 'rows'))) return exitJust(X_SYNTAX);
      foreach ($rows as $row) {
        extract(just('main other permission', (array) $row, NULL));
        foreach ([$main, $other] as $uid) if (!db\exists('users', "uid=:uid AND uid $uidCrit", compact('uid'))) return exitJust(X_SYNTAX);
        if (($perm = array_search($permission, ray(B_PERMISSIONS))) === FALSE) return exitJust(X_SYNTAX);
        $otherNum = db\max('otherNum', 'u_relations', 'main=:main', compact('main')) + 1;
        r\acct($main)->newRelation(ray('other permission otherNum', $other, $perm, $otherNum));
      }
      break;

    case 'signups': // the accounts a scenario made by signing up, decoded (cgpay's tests check them)
      $names = function ($bits, $list, $sep = ',') { // names of the bits set, from a list like B_LIST or S_ALL (name:info, ...)
        $ks = ray($list); if (!is_int(key($ks))) $ks = array_keys($ks);
        return join($sep, array_filter($ks, fn($i) => u\getBit($bits, $i), ARRAY_FILTER_USE_KEY));
      };
      $rows = [];
      foreach (db\col('uid', 'users', $signups) as $uid) {
        $a = r\acct($uid);
        $rows[] = ['uid' => $uid, 'qid' => $a->mainQid] + (array) $a->account('fullName zip signed signedBy helper source')
        + ['email' => $a->email, 'phone' => $a->phone, 'task' => $a->task, 'flags' => $names($a->flags, B_LIST), 'risks' => $names($a->risks, K_ACCT_RISKS),
           'steps' => $names($a->steps, S_ALL, ' '), 'stepsLeft' => join(' ', $a->stepsLeft ?: []), 'code' => nni($a->oneTimePass ?: [], 'pass'),
           'manager' => $a->co ? db\get('u.fullName', 'u_relations r JOIN users u ON u.uid=r.other', 'r.main=:uid AND r.permission>=:perm', ['uid' => $uid, 'perm' => r\perm(B_MANAGE)]) : ''];
      }
      return exitJson($rows, X_OK);

    case 'clearSignups': // delete the accounts a scenario made by signing up
      foreach (db\col('uid', 'users', $signups) as $uid) {
        foreach (ray('sessions r_boxes app_tokens app_codes app_migrations device_trust signin_codes u_company users') as $t) db\q("DELETE FROM $t WHERE uid=:uid", compact('uid'));
        db\q('DELETE FROM u_relations WHERE main=:uid OR other=:uid2', ['uid' => $uid, 'uid2' => $uid]);
      }
      break;

    default: return exitJust(X_SYNTAX);
  }
  return exitJson('', X_OK);
}

/**
 * POST error: return an error message and success status = 0.
 * @param string $msg: the error message
 */
function postErr($msg) {
  u\loga('posterr', $res = ray('ok message', FALSE, $msg));
  exitJson($res, X_OK);
}

/**
 * Return the account corresponding to the given abbreviation.
 * @param string $cardId: the customer abbreviated account code.
 * @param string $requireCode: if true, $cardId must include the cardCode
 * @param bool $requireActive: if true, account must be active
 * @param string $err: (returned) error message, if any
 * @param bool $requireCode: require card code (FALSE for transactions)
 * @return: the customer's acct object (NULL if error)
 */
function getAcct($cardId, $requireCode = TRUE, $requireActive = TRUE, &$err = '') {
  include_once R_ROOT . '/cg-qr.inc';
  
  if (!$a = qr\acct($cardId, $requireCode)) {
    r\badCard($cardId, NULL);
    $err = t('That is not a %PROJECT account.');
    return FALSE;
  }
  if ($requireActive and !$a->ok) return !$err = t('That account is not active.');
//  if (r\foreignServer(r\uidRegion($a->agentId))) return !$err = 'wrong server for customer';
  return $a;
}

/**
 * Keep a refused transaction in tx_bads and tell staff. One taken offline (accepted on the device, goods given) is also
 * told to $mya, the account it was for, so the money can still be collected.
 */
function keepBadTx($a, $info, $msg) {
  global $mya;
  extract(just('offline amount created', $info, NULL));
  db\insert('tx_bads', just('version deviceId actorId otherId amount description created proof', $info) + ['offline' => (int) $offline, 'problem' => $msg]);
  $by = $mya->proSe ? '' : t(' (agent %agent)', 'agent', $mya->agentA->fullName);
  $dpy = ray('name account amount created by', $a ? $a->fullName : t('UNKNOWN'), $a ? $a->mainQid : '', u\fmtAmt(abs($amount)), fmtDt($created), $by); // a payment's amount is negative
  if ($offline) $mya->tell("bad forced tx|$msg", $dpy);
  r\tellTech("bad forced tx|$msg", $info + $dpy);
}

/**
 * Refuse a transaction, keeping it (see keepBadTx). The reply: ok=false with the reason, or (status other than X_OK) the
 * reason alone, kept only when offline.
 */
function badTx($a, $info, $msg, $status = X_OK) {
  if ($status == X_OK or nni($info, 'offline')) keepBadTx($a, $info, $msg);
  return $status == X_OK ? postErr($msg) : exitJust($msg, $status);
}

/**
 * Decode the device code using a public key from the appropriate server (just this one for now).
 * @param string $device: the b64encoded encrypted device code received from the device
 * @return: $device decoded into [qid, time, fullName] (FALSE if error) -- if app was set up pre 40200, returns [time, fullName]
 */
function decodeDevice($device) {
  if (test()) {
    if (!preg_match('/^dev[A-Z]$/', $device)) return FALSE;
    $qid = TEST_QID_HD . substr($device, -1, 1);
    $x = "$qid/12345/" . r\acct($qid)->fullName;
  } elseif (!$x = u\decryPP(u\b64decode($device), 'public')) return FALSE; // but we don't know yet how to do ssl public decryption from node.js
  return explode('/', $x, 3);
}

/**
 * Say whether short test device ids (devA) are given out and accepted: only in tests and on a developer's own machine.
 */
function testDevices() {return test() or isLOCAL;}

/**
 * Return the customer's account photo.
 */
function photoReturn($pic) {
  $max = 50; // arbitrary abbreviation length for logging and testing
  $message = strlen($pic) <= $max ? $pic : bin2hex(substr($pic, 0, $max)); // identifies pic in log w/out a big storage hit
  u\loga('out', compact('message'));

  if (test()) {
    $picNone = file_get_contents(R_DFT_PICTURE); // never a company photo
    if (u\starts(bin2hex(substr($picNone, 0, $max)), $message)) $message = 'no photo';
    f('t.output', $message); 
    $pic = $message;
  }

  if (strlen($pic) > $max) header("Content-type: image/jpeg");
  return exitJust($pic, X_OK);
}

/**
 * Check the validity of a specified deviceId and actorId.
 * @param string $arg: the endpoint
 * @param assoc $params: the parameters
 * @param bool $requireActive: if true, account must be active
 * @param bool $noBox: if true, don't bother with a boxId
 * @return <ok> or exist with an error status
 */
function authOk($arg, $params, $requireActive, $noBox = FALSE) {
  global $mya;

  if ($deviceId = nni($params, 'deviceId')) { // identify user if deviceId specified
    if (!$actorId = nni($params, 'actorId')) return exitJust(X_SYNTAX);
    if (!$mya = getAcct($actorId, FALSE, $requireActive)) return exitJust(X_UNAUTH);
    if ($deviceId == 'dev' . $mya->fullName[0] and testDevices()) { // for example devA
      // accept it when testing
    } else {
      list ($qid, $two) = decodeDevice($deviceId); // pre 40200 app had just time/fullName (now qid/time/fullName)
      if ($qid != $mya->mainQid and $two != $mya->fullName) return exitJust(X_UNAUTH);
    }
    $device = substr($deviceId, 0, DEVICE_MAXLEN);
    if (!$noBox) $mya->boxId($device, nni($params, 'version', -1)); // find device in the db or put it there
  } elseif (!in($arg, 'accounts handoff lostPassword testops')) return exitJust(X_UNAUTH);

  return TRUE;
}

/**
 * Convert the version to a number.
 */
function fixVersion(&$params) {
  extract(just('version', $params, NULL));
  if (!$version) exitJust(X_SYNTAX);
  $vv = explode('.', $version);
  if (count($vv) == 3) $params['version'] = $vv[0] * 10000 + $vv[1] * 100 + $vv[2] * 1;
}

/**
 * The origins of the legacy app that may call /handoff with the session cookie.
 */
function handoffOrigins() {
  return HANDOFF_ORIGINS;
}

// Dev only: the legacy app on any localhost port (parallel test slots each use their own).
function handoffOriginOk($origin) {
  return in_array($origin, handoffOrigins()) or (isDEV and preg_match('~^http://localhost:\d+$~', $origin));
}

function setHeaders($arg = '') {
  $origin = nni($_SERVER, 'HTTP_ORIGIN');
  if ($arg == 'handoff' and $origin and handoffOriginOk($origin)) { // credentials need an exact origin, not *
    header("Access-Control-Allow-Origin: $origin");
    header('Vary: Origin');
  } else header('Access-Control-Allow-Origin: *');
  header('Access-Control-Allow-Methods: *'); // GET,HEAD,OPTIONS,POST,PUT
  header('Access-Control-Allow-Headers: Access-Control-Allow-Headers, Origin,Accept, X-Requested-With, Content-Type, Access-Control-Request-Method, Access-Control-Request-Headers');
  header('Access-Control-Expose-Headers: *');
  header('Access-Control-Allow-Credentials: true');

  if (nni($_SERVER, 'REQUEST_METHOD') === 'OPTIONS') { // need preflight here
    header('Access-Control-Allow-Headers: Origin, X-Requested-With, Content-Type, Accept');
    header('Access-Control-Max-Age: 86400'); // add cache control for preflight cache
    header('Cache-Control: public, max-age=86400'); // @link https://httptoolkit.tech/blog/cache-your-cors/
    header('Vary: origin');
    exit(0);
  }

}
