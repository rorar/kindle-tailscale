# For tailnet admins

**For whom:** You manage the tailnet and you want to add the Kindle safely.
**What you can do after this:** You log in the Kindle with its own tag and permit only the services that it needs.

## Recommendation in brief

1. Create a tag `tag:kindle`.
2. Log in the Kindle with a one-off, pre-approved auth key with this tag. Or log in with the link first and give it the tag afterwards.
3. Permit `tag:kindle` only the ports of your book servers.
4. Permit SSH to the Kindle only for your admins, with `check`.

Devices with a tag do not belong to a user. For this reason, their key does not expire. For the same reason, Taildrop does not work on a Kindle with a tag, see "Taildrop and tags" below.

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
| Taildrop to the Kindle | only without a tag | only without a tag |

The Kindle does not advertise subnet routes or an exit node, unless you set this with `extra_up_args`.

## Taildrop and tags

Taildrop sends files only between devices of the same user. A device with a tag belongs to no user. For this reason, Taildrop does not work to and from a Kindle with `tag:kindle`. Sources:

- Tailscale documentation on Taildrop: <https://tailscale.com/docs/features/taildrop>
- GitHub issue tailscale/tailscale#16612: <https://github.com/tailscale/tailscale/issues/16612>

On a Kindle Paperwhite 4 with `tag:kindle`, `tailscale file cp` from a computer to the Kindle failed with "cannot send files: peer is owned by a different user".

The package detects the tag. With a tag, the app shows "Not possible: this Kindle has an ACL tag." in the row "Taildrop" and does not offer **Receive**.

Choose one of 2 setups:

| Setup | Advantage | Disadvantage |
| --- | --- | --- |
| Kindle with `tag:kindle` | Your rules limit the Kindle to the services that it needs. The key does not expire. | No Taildrop |
| Kindle without a tag, logged in as a user | Taildrop works. | The Kindle belongs to this user and gets the rights of this user. The key expires like the keys of other devices of this user. |

Without a tag, a person who holds the Kindle can reach each device that this user can reach. For this reason, this guide recommends the tag.

## Device name

The user sets the device name in the app, as `hostname`. The default is `kindle`. With several Kindles in one tailnet, give each Kindle its own name, for example kindle-anna.

A changed device name takes effect at the next connect. It changes the machine name and the MagicDNS name of the Kindle, for example from `kindle` to `kindle-anna`. If you renamed the Kindle in the admin console before, the name from the admin console stays.

- Rules with `tag:kindle` stay valid. They do not use the name.
- The Tailscale address of the Kindle stays the same. Entries under `hosts` with this address stay valid.
- Change the old MagicDNS name in each place that uses it, for example in an SSH command.

## Remove the Kindle

1. Remove the Kindle in the admin console under *Machines*.
2. On the Kindle, delete the folder `/var/local/tailscale` over SSH. If you do not do this, the Kindle continues to try to connect with the old key.
