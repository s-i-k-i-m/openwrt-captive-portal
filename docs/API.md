# HTTP API

Both endpoints live on the portal's own server (`http://<router>:8081`), are
`application/json`, and send `Cache-Control: no-store`.

## Client — `/cgi-bin/api`

| Request | Meaning |
| --- | --- |
| `GET ?action=status` | session of the calling device |
| `POST action=login` `user=..&pass=..` | sign in; sets the `portal` cookie |
| `POST action=logout` | sign out; clears the cookie |

Signed in:

```json
{"ok":true,"logged_in":true,"user":"ted","mac":"10:f6:0a:a7:c5:60",
 "ip":"192.168.1.236","expires":1796240495,
 "used":9570949,"quota":3145728,"left":0,"over":1,"now":1796154335}
```

Signed out: `{"ok":true,"logged_in":false,"ip":"192.168.1.236","now":...}`

| `error` | When |
| --- | --- |
| `bad-credentials` | wrong user/password |
| `empty-credentials` | `user` or `pass` missing |
| `quota-exceeded` | account is over its data cap |
| `too-many-attempts` | 10 failed logins from this IP within 10 min |
| `invalid-user` | user name rejected by the syntax check |

`quota` is in bytes, `0` = unlimited; `left` is `-1` when unlimited; `over` is `1`
when the account is out of quota (the device is already cut off).

## Admin — `/cgi-bin/admin`

Requires the `portal_admin` cookie, obtained with:

```sh
curl -c jar -d 'pass=<admin-password>' 'http://192.168.1.1:8081/cgi-bin/admin?action=login'
```

| Action | Method / body | Effect |
| --- | --- | --- |
| `login` | `POST pass=..` | sets cookie (2 h) |
| `logout` | `POST` | clears cookie |
| `state` | `GET` | `{gate, users[], devices[]}` |
| `create` | `POST user=..&pass=..&quota=50GB` | add or update an account |
| `setquota` | `POST user=..&quota=50GB\|0` | change the cap and re-sync |
| `setpass` | `POST user=..&pass=..` | new password |
| `delete` | `POST user=..` | remove account and end its sessions |
| `reset` | `POST user=..\|all` | zero counted usage |
| `kick` | `POST target=<user\|mac>` | sign a device out |
| `gate` | `POST on=1\|0` | enable/disable the portal gate |

`state` example:

```json
{"ok":true,"gate":1,
 "users":[{"name":"ted","used":17225442,"quota":0,"left":-1,"over":0,"sessions":1},
          {"name":"farbod","used":1495946,"quota":53687091200,"left":53685595254,"over":0,"sessions":1}],
 "devices":[{"mac":"10:f6:0a:a7:c5:60","user":"ted","ip":"192.168.1.236","used":18721388}]}
```

Errors: `auth-required`, `lan-only`, `bad-password`, `too-many-attempts`,
`invalid-user`, `invalid-quota`, `missing-target`.

Quota strings accept `KB/MB/GB/TB` (case-insensitive) or plain bytes; `0` is
unlimited.
