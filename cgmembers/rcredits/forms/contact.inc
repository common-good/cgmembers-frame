<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;
use CG\Backend as be;
use CG\Util as u;
use CG\Db as db;

/**
 * Contact Information: the node app has the page now. Come back here to the dashboard if no node app is configured.
 */
function formContact($form, &$sta) {
  return w\go(CGPAY_URL ? CGPAY_URL . '/settings/contact' : 'dashboard');
}
