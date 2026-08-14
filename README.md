# Description

Generic test for IP-based rate-limit / brute-force-throttle bypass via
spoofed client-IP headers (X-Forwarded-For / X-Real-IP). This works against
ANY target that throttles by client IP and trusts a client-supplied
forwarding header (over-broad reverse-proxy / trusted_proxies config):
WAFs, API gateways, login limiters, custom apps, etc.

It fires N failed auth attempts, rotating the spoofed source IP each request.
If throttling is bound to the *real* client IP, the delay climbs and/or the
status changes regardless of the spoofed header. If it stays flat, each
spoofed IP is treated as a fresh client -> throttling is bypassable.

The defaults (login path, field names) are set for a Nextcloud form login,
but every one of them is a prompt -- change them for any other target:
  - WordPress : path /wp-login.php,        fields log / pwd
  - JSON API  : see the note near the curl call to switch to a JSON body
  - other app : whatever its login endpoint and field names are

**AUTHORIZED USE ONLY: run this only against systems you own or have explicit written permission to test.**

# Usage

```bash
./ratelimit-bypass-test.sh
Target base URL (e.g. https://target.example): https://example.com
Login path [/index.php/login]: /login.php
Username field name [user]: user
Password field name [password]: password
Username value to test [admin]: johndoe
Number of attempts [30]:
```

### Example of result
```bash
[*] Target   : https://example.com/login.php
[*] Fields   : user=johndoe  password=wrong-N
[*] Attempts : 30
[*] Method   : rotating X-Forwarded-For / X-Real-IP per request

TRY   SPOOFED-IP       CODE   TIME(s)
---   ----------       ----   -------
1     10.10.0.2        303    0.191384
2     10.10.0.3        303    0.099414
3     10.10.0.4        303    0.100916
4     10.10.0.5        303    0.097224
5     10.10.0.6        303    0.098806
6     10.10.0.7        303    0.100861
7     10.10.0.8        303    0.104591
8     10.10.0.9        303    0.104137
9     10.10.0.10       303    0.114964
10    10.10.0.11       303    0.096118
11    10.10.0.12       303    0.103512
12    10.10.0.13       303    0.096714
13    10.10.0.14       303    0.098016
14    10.10.0.15       303    0.105742
15    10.10.0.16       303    0.099337
16    10.10.0.17       303    0.104629
17    10.10.0.18       303    0.103561
18    10.10.0.19       303    0.146520
19    10.10.0.20       303    0.121964
20    10.10.0.21       303    0.114935
21    10.10.0.22       303    0.111622
22    10.10.0.23       303    0.127668
23    10.10.0.24       303    0.104459
24    10.10.0.25       303    0.104651
25    10.10.0.26       303    0.106725
26    10.10.0.27       303    0.094043
27    10.10.0.28       303    0.094021
28    10.10.0.29       303    0.105236
29    10.10.0.30       303    0.116743
30    10.10.0.31       303    0.090413

[*] Done. How to read this:
    - Rising TIME(s), or CODE turning to 429 => throttling is active
      and bound to the real client IP. Bypass FAILED (this is the good outcome).
    - Flat TIME(s) and a constant CODE across all tries => throttling is
      likely keyed off the spoofed header -> review trusted_proxies scope.

    Tip: for a clean comparison, run once WITHOUT spoofing (fixed IP) to
    confirm throttling engages, then compare against this rotating run.
```


