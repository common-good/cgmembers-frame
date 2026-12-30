<?php
namespace CG\Web;
use CG\Web as w;
use CG as r;

/**
 * Close Account: the node app's close-account page does it (the same page the app stores link to). Without a node app, the Unsubscribe page explains how.
 */
function formCloseAccount($form, &$sta) {
  return w\go(($url = w\nodeUrl()) ? "$url/close-account" : '/unsubscribe');
}
