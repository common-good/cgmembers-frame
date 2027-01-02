<?php
namespace CG\Web;

use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\DB as db;
use CG\Admin as a;
use CG\Web as w;

/**
 * Generates the execute form.
 */
function formPhp($form, &$sta, $res = '') {
  if (!r\phpWindowOk()) return softErr(tr('no page permission', 'page', 'PHP'));
  $res = item($res, BARE);
  $code = areaFld(BARE, '', dft(getV('code')));
///  $code = str_replace('href', 'hruf', $code); // needed occasionally if we type something that looks like a hack
  $submit = t('Execute Code');
  return cgform(compact('res', 'code', 'submit'), 'wide nolabs');
}

function formPhp_validate($form, &$sta) {
  global $mya;
  if (!r\phpWindowOk()) return w\err(tr('no page permission', 'page', 'PHP'));
  extract(just('code', $sta['input']));

  if (!!isPRODUCTION) { // safety precaution
    $code = str_replace("\r", '', $code);
    if (strstr($code, "\n", TRUE) != $mya->agentA->name) return w\err(t('You are on the PRODUCTION server, so you can\'t do that.'));
    $sta['input']['code'] = substr(strstr($code, "\n"), 1);
  }
}

/**
 * Return the "use" statements that let typed-in code use our usual namespace aliases (here and in admin/php.php).
 */
function phpUses() {
  $u = 'r:, db:\DB, qr:\QR, be:\Backend, u:\Util, a:\Admin, w:\Web, cr:\Cron, s:\Smart, v:\Vote, k:\Risk';
  if (!isPRODUCTION) $u .= ', t:\Testing';
  foreach (ray($u) as $k => $v) $uses[] = "use CG$v as $k;";
  return join('', $uses);
}

/**
 * Process PHP execute form submissions.
 * WARNING: ALL ERRORS are suppressed on this page
 */
function formPhp_submit($form, &$sta) {
  extract(just('code', $sta['input']));
  \setV('code', $code); // remember for next time

  $code = phpUses() . str_replace('<.', '<', $code); // fudge around drupal's sanitizing of all HTML
  
  ob_start();
  try {
    eval($code);
  } catch (\CompileError $e) {
    say(t('<b>COMPILE:</b> %msg - line %line', 'msg line', $e->getMessage(), $e->getLine()), 'err');
  }
  say(pr(ob_get_clean()));
  //  w\go('sadmin/php/');
}
