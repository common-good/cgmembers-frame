Feature: CGPay trust
AS the node cgpay app
I WANT PHP to say whether the member trusts this browser, and to trust it or stop trusting it
SO the member can choose on the node app's This device page whether signing in here skips the emailed passcode.

Setup:
  Given members:
  | uid  | fullName | email | flags  | pass |*
  | .ZPA | Abe One  | a@    | ok     | Aa1  |
  | .ZPB | Bea Two  | b@    | ok,mfa | Bb2  |

# Rule: the reply says whether the browser is trusted for the member, after any change asked for

Scenario: The node app asks about a browser the member does not trust
  When cgpay posts "trust" with:
  | uid  | key |*
  | .ZPB | aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  |
  Then we reply "ok" with JSON values:
  | trusted |*1
  | 0       |

Scenario: The node app trusts a browser, then stops trusting it
  When cgpay posts "trust" with:
  | uid  | key | trust |*
  | .ZPB | aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  | 1     |
  Then we reply "ok" with JSON values:
  | trusted |*1
  | 1       |
  And count "device_trust" is 1

  When cgpay posts "trust" with:
  | uid  | key |*
  | .ZPB | aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  |
  Then we reply "ok" with JSON values:
  | trusted |*1
  | 1       |

  When cgpay posts "trust" with:
  | uid  | key | trust |*
  | .ZPB | aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  | 0     |
  Then we reply "ok" with JSON values:
  | trusted |*1
  | 0       |
  And count "device_trust" is 0

Scenario: Trust is for one member and one browser
  When cgpay posts "trust" with:
  | uid  | key | trust |*
  | .ZPB | aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  | 1     |
  And cgpay posts "trust" with:
  | uid  | key  |*
  | .ZPA | aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa   |
  Then we reply "ok" with JSON values:
  | trusted |*1
  | 0       |

  When cgpay posts "trust" with:
  | uid  | key  |*
  | .ZPB | bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb  |
  Then we reply "ok" with JSON values:
  | trusted |*1
  | 0       |

# Rule: a bad request changes nothing

Scenario: The node app sends a key that is not a device key
  When cgpay posts "trust" with:
  | uid  | key    | trust |*
  | .ZPB | abc123 | 1     |
  Then we reply "syntax"
  And count "device_trust" is 0
