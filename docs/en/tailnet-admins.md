# For tailnet admins

**For whom:** You manage the tailnet and you want to add the Kindle safely.
**What you can do after this:** You log in the Kindle with its own tag and permit only the services that it needs.

## Recommendation in brief

1. Create a tag `tag:kindle`.
2. Log in the Kindle with a one-off, pre-approved auth key with this tag. Or log in with the link first and give it the tag afterwards.
3. Permit `tag:kindle` only the ports of your book servers.
4. Permit SSH to the Kindle only for your admins, with `check`.

Devices with a tag do not belong to a user. For this reason, their key does not expire.

## Auth keys

| Type | Recommendation | Reason |
| --- | --- | --- |
| Single-use ("one-off") | yes | The key is in the USB storage (FAT) for a short time. A person can recover deleted files there. A used single-use key has no value. |
| Approved in advance ("pre-approved") | yes, if you use device approval | If not, the Kindle waits for your approval. |
| With tag `tag:kindle` | yes | The Kindle gets the correct permissions immediately. |
| Usable again ("reusable") | no | A person who finds the key can log in more devices. |
| Temporary ("ephemeral") | no | The Kindle would drop out of the tailnet at each longer pause. |

## Example rules (HuJSON)

Add the parts to your existing policy. Replace the address with the address of your server.

```hujson
{
  "tagOwners": {
    "tag:kindle": ["autogroup:admin"],
  },

  "hosts": {
    "bookserver": "100.64.0.10",
  },

  "grants": [
    // The Kindle can reach only Komga (25600) and one OPDS service (5299).
    {"src": ["tag:kindle"], "dst": ["bookserver"], "ip": ["tcp:25600", "tcp:5299"]},
  ],

  "ssh": [
    // root SSH to the Kindle only for admins, with a new login.
    {
      "action": "check",
      "src":    ["autogroup:admin"],
      "dst":    ["tag:kindle"],
      "users":  ["root"],
    },
  ],

  "tests": [
    {
      "src":    "tag:kindle",
      "accept": ["bookserver:25600", "bookserver:5299"],
      "deny":   ["bookserver:22", "bookserver:443"],
    },
  ],
}
```

Caution with a rule `"src": ["*"]`: `*` includes devices with a tag. Then the Kindle can still reach everything. In this rule, replace `*` with `autogroup:member`.

## What the Kindle can do in the network

| Direction | Mode `userspace` | Mode `tun` |
| --- | --- | --- |
| Kindle → tailnet | only programs with a proxy setting (`127.0.0.1:1055`) | all programs |
| Tailnet → Kindle, TCP | yes | yes |
| Tailnet → Kindle, UDP | no | yes |
| Tailscale SSH to the Kindle | if `ssh=on` and your rules permit it | if `ssh=on` and your rules permit it |
| Taildrop | yes | yes |

The Kindle does not advertise subnet routes or an exit node, unless you set this with `extra_up_args`.

## Remove the Kindle

1. Remove the Kindle in the admin console under *Machines*.
2. On the Kindle, delete the folder `/var/local/tailscale` over SSH. If you do not do this, the Kindle continues to try to connect with the old key.
