# Lab 7 — Identities, Access Keys & Public Access

**Goal:** control *who* can reach the store. Create a **user** with her own **access key**, prove that
**authentication** is enforced (correct key in, wrong key out), inspect the **policy** attached to her,
and open one bucket for **anonymous** public download.

## The idea

Every S3 request is signed with an **access key + secret** (AWS SigV4). RustFS verifies that signature
on every call, then checks the identity's **policy** — a document naming the actions
(`s3:GetObject`, `s3:PutObject`, …) it may perform. RustFS ships the familiar built-ins: `readonly`,
`writeonly`, `readwrite`, `consoleAdmin`.

- The **root** credentials (`rustfsadmin`) can do anything, including creating other users.
- A **user** gets her own key pair; you attach a policy to say what she's allowed to do.
- A bucket can also be made **anonymously readable** (a public-download policy) — how you host public
  files — while every other bucket stays private and requires a valid signature.

```
root admin ─▶ creates user 'alice' (access key + secret) ─▶ attaches a policy
   alice + correct secret  → authenticated ✓
   alice + wrong secret     → rejected ✗   (signature fails)
   unknown identity         → rejected ✗
   anonymous                → allowed only on an opt-in public bucket
```

This lab runs commands as four identities: the **root** admin, **alice** (her own key), a **bad-key**
client (alice's name, wrong secret), and an **anonymous** client with no credentials.

> **A note on enforcement.** RustFS is a young project. Its **authentication** (verifying who you are) is
> solid and is what this lab verifies. Fine-grained **authorization** enforcement — e.g. a `readonly`
> policy actively *blocking* a write — is still maturing in the current build, so this lab does not
> assert it. You'll still see the policy created and attached; treat write-blocking as best-effort today.

## Run it

```bash
make up       # start a single node + mc client
make demo     # create alice, test good/bad/unknown keys, then open a public bucket
make verify   # automated PASS/FAIL checks
make clean    # stop and delete volumes
```

## What to look for

- `mc admin user info rfs alice` shows her attached **readonly** policy.
- Alice's **correct** key reads and lists the bucket.
- The demo also *tries* a wrong secret; whether it's blocked depends on the build's authorization
  maturity (see the note above) — it's shown, not asserted.
- The **anonymous** client can read the bucket you explicitly marked public.

## What `make verify` checks

*(Only deterministic behavior is asserted — see the enforcement note above.)*

1. A user (**alice**) with an access key is created and listed.
2. `user info` shows the **attached policy**.
3. Alice's access key **authenticates** and reads the object.
4. Alice's access key **lists** the bucket.
5. A bucket can be marked for **anonymous download** and the setting reads back.
6. An **anonymous** client reads the **opt-in public** bucket.
