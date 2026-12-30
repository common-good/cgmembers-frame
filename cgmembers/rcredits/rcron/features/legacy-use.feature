Feature: Legacy Use
AS an administrator
I WANT a weekly count of the devices still using the old apps, and of the phones moved to the new app
SO I know when the old apps' API, address and websocket port can be turned off

Setup:
  Given members:
  | uid  | fullName | flags  |*
  | .ZZA | Abe One  | ok     |
  | .ZZB | Bea Two  | ok     |
  | .ZZC | Corner   | ok,co  |

# Rule: The count is of devices that called the old apps' API in the last 30 days, the old Android app and the legacy web app apart; the store app's devices do not count.

Scenario: Cron counts the devices still using the old apps
  Given these "r_boxes":
  | uid  | channel  | code                                                             | version | access   |*
  | .ZZA | %TX_APP  | oldAndroidDevice1                                                | 316     | %now-1d  |
  | .ZZB | %TX_APP  | legacyWebDevice1                                                 | 40206   | %now-2d  |
  | .ZZC | %TX_APP  | legacyWebDevice2                                                 | 40206   | %now-29d |
  | .ZZC | %TX_APP  | legacyWebDevice3                                                 | 40206   | %now-31d |
  | .ZZA | %TX_APP  | 0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef | 40206   | %now-1d  |
  | .ZZB | %TX_APP  | app17                                                            | 40206   | %now-1d  |
  | .ZZB | %TX_WEB  | browserCookie1                                                   | 40206   | %now-1d  |
  When cron runs "everyWeek"
  Then we email "legacy-use" to member "wspademan@commongood.earth" with subs:
  | android | web | moved | total | noFrame |*
  | 1       | 2   | 0     | 3     | 1       |

# Rule: The email stops once nobody uses the old apps, after saying so once.

Scenario: The first week with no devices still says so
  Given variable "legacyUse" is "3"
  When cron runs "everyWeek"
  Then we email "legacy-use" to member "wspademan@commongood.earth" with subs:
  | android | web | moved | total | noFrame |*
  | 0       | 0   | 0     | 0     | 1       |

Scenario: Later weeks with no devices send nothing
  Given variable "legacyUse" is "0"
  When cron runs "everyWeek"
  Then we do not email "wspademan@commongood.earth"
