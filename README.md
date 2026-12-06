# commit

Group habit accountability with stakes, as a Gno.land realm.

**Status: step 1 of 5.** You can create a group, join it by staking, and get a
refund if it never fills. Check-ins and payouts are not written yet.

> **Test money only.** In this version, stakes in a group that reaches 3 members
> cannot be withdrawn. Use the smallest stake (0.1 GNOT) while testing.

## Rules in this version

- A group is invite only: the creator lists friends' addresses (2 to 9).
- The ugnot sent with `CreateGroup` sets the stake and pays the creator's share.
- Each friend sends exactly that amount with `Join` before joining closes.
- At least 3 members must stake. If not, each one calls `Refund`.
- Stake: 0.1 to 1,000,000 GNOT. Name: up to 50 bytes.
- Only a direct wallet call can stake (another contract cannot).

| Function | Arguments | Send |
|---|---|---|
| `CreateGroup` | name, invitees (comma separated), joinMinutes, durationMinutes | your stake |
| `Join` | group id | exactly the stake |
| `Refund` | group id | nothing |

## Deploy to Onyx

1. Install the tools (Linux or macOS; on Windows use WSL):

       curl -fsSL https://raw.githubusercontent.com/gnolang/gno/master/misc/install.sh | sh -s -- --version v1.8.0

2. Create a key and save the 24 words somewhere safe. Do not reuse a wallet that
   holds real money.

       gnokey add rehna
       gnokey list

3. Get test GNOT for that `g1...` address at https://faucet.gno.land (pick Onyx).

4. Deploy:

       ./deploy.sh <your-g1-address> rehna

5. Wait a few seconds, then open the printed page. A new package is switched on
   shortly after upload; if a call fails straight away, retry.

A deployed realm cannot be edited. To ship a change, deploy a new version:
`./deploy.sh <address> rehna v1`.

## Try it

Create a group (0.1 GNOT stake, 10 minutes to join, 1 hour habit). Replace the
three values in angle brackets:

    gnokey maketx call \
      -pkgpath gno.land/r/<your-g1-address>/commit/v0 \
      -func CreateGroup \
      -args "Morning run" -args "<friend1>,<friend2>" -args 10 -args 60 \
      -send 100000ugnot \
      -gas-wanted 15000000 -gas-fee 40000ugnot \
      -chainid onyx-1 -remote https://rpc.onyx.testnets.gno.land:443 \
      -broadcast rehna

Friends use the same command with `-func Join -args 1 -send 100000ugnot` and
their own key. `Refund` is `-func Refund -args 1` with no `-send`.

On top of the stake, the chain locks a storage deposit for the data a call
saves. On a local test chain: deploying locked about 1.65 GNOT, creating a
group about 0.55 GNOT, joining under 0.01 GNOT.

## Run the tests

    git clone --depth 1 --branch v1.8.0 https://github.com/gnolang/gno
    cd gno && make install.gno
    mkdir -p examples/gno.land/r/demo/commit/v0
    cp <this-folder>/realm/* examples/gno.land/r/demo/commit/v0/
    cd examples && gno test -v ./gno.land/r/demo/commit/v0

## What it cannot do

The contract cannot know whether a habit really happened. That will rest on
group members checking each other (step 2), so join people you trust.
