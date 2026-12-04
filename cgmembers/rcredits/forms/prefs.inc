<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;

/**
 * Account Preferences: the node app has the page now. Come back here to the dashboard if no node app is configured.
 */
function formPrefs($form, &$sta) {
  return w\go(CGPAY_URL ? CGPAY_URL . '/settings/preferences' : 'dashboard');
}
