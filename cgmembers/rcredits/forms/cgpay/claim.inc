<?php
namespace CG\Web;
use CG as r;
use CG\Db as db;

require_once __DIR__ . '/token.inc';

/**
 * /cgpay/claim: the store app trades a legacy device's one-time code (from /api/migrate) for a token that reaches only that device's account.
 *   body: {code, label, deviceKey}; 200 as /cgpay/signin plus {account, mode}; 401 {error: bad-code}; 403 {error: not-allowed}
 *   Instead of the code, {nonce}: the random value the store app made when it opened the legacy app itself (Android); 401 bad-code until the legacy app has asked.
 *   mode: how the app should start ({lockAccount, lockSettings, selfServe, ownerOperated}, see migrate() in api.inc).
 *   With web=1 (a browser without the store app), the reply is instead {code}, a one-time code for /app-enter that opens the live dashboard.
 *   A company's cash register has no live dashboard (403 {error: register}); its code stays good for the store app.
 */
function cgpayClaim() {
  if (($in = appIn()) === FALSE) return;
  $now = now();
  [$k, $h] = ($nonce = (string) nni($in, 'nonce')) ? ['nonceHash', appHash($nonce)] : ['codeHash', appHash(nni($in, 'code'))];
  if (!$row = db\row('app_migrations', "$k=:h AND claimed IS NULL AND expires>:now", compact('h', 'now'))) return appErr('bad-code', X_UNAUTH);
  $mode = json_decode($row->mode, TRUE);
  $uid = (int) $row->uid; $account = (int) $row->account;
  $web = (bool) nni($in, 'web');
  if ($web && r\acct($account)->co && !$mode['ownerOperated']) return appErr('register', X_FORBIDDEN);
  if (!r\acct($uid)->ok or !appMayAct($uid, $account)) return appErr('not-allowed', X_FORBIDDEN);
  if (!db\q('UPDATE app_migrations SET claimed=:now WHERE id=:id AND claimed IS NULL', ['now' => $now, 'id' => $row->id])->rowCount()) return appErr('bad-code', X_UNAUTH); // one atomic claim, so two calls with the same code cannot both win
  if (!$web) return appIssue($uid, nni($in, 'label'), nni($in, 'deviceKey'), FALSE, $account, $account, compact('mode'));
  [, $tokenId] = appNewToken($uid, 'web', NULL, FALSE, $account);
  return exitJson(['code' => appCode($uid, $tokenId, $account, 'dashboard')], X_OK);
}
