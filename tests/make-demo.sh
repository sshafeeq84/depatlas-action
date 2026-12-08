#!/usr/bin/env bash
# Builds two small services (payments, checkout) as git repos under $1, their
# org graph ($1/org-graph.json), and two branches of payments: `breaking`
# (adds a required parameter to a function checkout calls) and `harmless`.
# Leaves payments on `breaking`. Needs git and `depatlas`.
set -euo pipefail
dest="${1:?usage: make-demo.sh DIR}"
mkdir -p "$dest"
dest="$(cd "$dest" && pwd)"
g() { git -c user.email=t@e.st -c user.name=test "$@"; }

cd "$dest"
mkdir -p payments/payments payments/.github checkout/checkout checkout/.github
printf '[project]\nname = "payments"\nversion = "1.0.0"\n' > payments/pyproject.toml
touch payments/payments/__init__.py
printf 'def charge(order_id, amount):\n    return amount\n' > payments/payments/api.py
echo '* @acme/payments-team' > payments/.github/CODEOWNERS
printf '[project]\nname = "checkout"\nversion = "1.0.0"\n' > checkout/pyproject.toml
touch checkout/checkout/__init__.py
printf 'from payments.api import charge\n\n\ndef pay(cart):\n    return charge(cart.id, cart.total)\n' > checkout/checkout/flow.py
echo '* @acme/checkout-team' > checkout/.github/CODEOWNERS
for r in payments checkout; do (cd "$r" && g init -q -b main && g add -A && g commit -qm initial); done
printf 'repos:\n  - path: payments\n  - path: checkout\n' > org.yml
depatlas scan-all --config org.yml --db org.db --export org-graph.json > /dev/null 2>&1

cd payments
g checkout -q -b breaking
printf 'def charge(order_id, amount, currency):\n    return amount\n' > payments/api.py
g commit -qam "require currency"
g checkout -q main
g checkout -q -b harmless
printf '# a comment\n' >> payments/api.py
g commit -qam "comment"
g checkout -q breaking
