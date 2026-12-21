Feature: Crash reports
AS a member of the tech team
I WANT every crash and warning report from a live site to reach me
SO I hear about failures even on a server with no mail program of its own.

# Rule: a report never carries the request's credentials (cookies, tokens, passwords, keys)

Scenario: A crash report leaves out the request's credentials
  When a crash report describes a request with:
  | REQUEST_URI | HTTP_HOST | HTTP_COOKIE | HTTP_X_CG_INTERNAL_TOKEN | HTTP_AUTHORIZATION | PHP_AUTH_PW |*
  | /zz         | zz.test   | zzSecret    | zzSecret                 | zzSecret           | zzSecret    |
  Then the crash report shows only: "REQUEST_URI HTTP_HOST"

# Rule: a report goes by Postmark, like the rest of the system's email; if that fails, by PHP's mail(); if both fail, the site carries on

Scenario: A crash report goes by Postmark
  When the site sends crash report "zzBoom" with Postmark "working" and mail "working"
  Then the crash report went by "postmark" to "%TECH_EMAIL"

Scenario: A crash report goes by mail when Postmark fails
  When the site sends crash report "zzBoom" with Postmark "failing" and mail "working"
  Then the crash report went by "mail" to "%TECH_EMAIL"

Scenario: A crash report that cannot be sent does not stop the site
  When the site sends crash report "zzBoom" with Postmark "failing" and mail "failing"
  Then the crash report went by "nothing" to ""
