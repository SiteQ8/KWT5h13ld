#!/usr/bin/env bash
# Runs the modules on a made-up server and checks what they say. This machine is neither read nor changed.
#   sudo tests/run.sh
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ ${EUID} -eq 0 ]] || { echo "It needs root to make the server: sudo tests/run.sh"; exit 1; }
work="$(mktemp -d)"; trap 'rm -rf "${work}"' EXIT
passed=0; failed=0; said=""

fresh() { "${here}/server.sh" make "${work}" || exit 1; }
run() { said="$("${here}/server.sh" do "${work}" "./kwt5h13ld.sh -q $*" 2>&1)"; }
# a command that answers something else in one test
answers() { printf '#!/usr/bin/bash\n%s\n' "$2" > "${work}/root/usr/local/bin/$1"; chmod 755 "${work}/root/usr/local/bin/$1"; }
ok() { if [[ "$2" == yes ]]; then passed=$((passed + 1)); else failed=$((failed + 1)); printf 'FAILED  %s\n%s\n\n' "$1" "$(sed 's/^/        /' <<< "${said}")"; fi; }
is() { if grep -qF -- "  $2  $3" <<< "${said//  $2    /  $2  }"; then ok "$1" yes; else ok "$1" no; fi; }     # is TITLE pass|look|stop TEXT
says() { if grep -qF -- "$2" <<< "${said}"; then ok "$1" yes; else ok "$1" no; fi; }
silent() { if grep -qF -- "$2" <<< "${said}"; then ok "$1" no; else ok "$1" yes; fi; }

# ---- the firewall
fresh; run net-firewall
is "iptables filters on its own" pass "What comes in is filtered, by iptables"
says "ufw that is off is not taken for the firewall" "ufw is installed and switched off"
is "the policy of FORWARD" look "What no rule names is let through in FORWARD"
answers iptables 'case "$*" in *FORWARD*) echo "-P FORWARD ACCEPT";; *INPUT*) echo "-P INPUT ACCEPT";; -S) printf -- "-P INPUT ACCEPT\n-P FORWARD ACCEPT\n-P OUTPUT ACCEPT\n";; *) printf "Chain INPUT (policy ACCEPT)\n\nChain FORWARD (policy ACCEPT)\n\nChain OUTPUT (policy ACCEPT)\n\n";; esac'
run net-firewall; is "no rule at all, with ufw off" look "Nothing filters what comes in. Installed: ufw, iptables"
run comply-pci; is "the same for PCI DSS" look "No firewall filters what comes in"
answers ufw 'echo "Status: active"'; run net-firewall; is "ufw that is on" pass "What comes in is filtered, by ufw"
answers ufw 'echo "Status: inactive"'
answers nft 'printf "table inet filter {\n\tchain input {\n\t\ttype filter hook input priority filter; policy drop;\n\t\ttcp dport 22 accept\n\t}\n}\n"'
run net-firewall; is "nftables on its own" pass "What comes in is filtered, by nftables"
answers nft 'printf "table ip filter {\n\tchain FORWARD {\n\t\ttype filter hook forward priority filter; policy drop;\n\t}\n}\n"'
run net-firewall; is "the tables of Docker are no firewall" look "Nothing filters what comes in"
answers iptables 'case "$*" in *INPUT*) printf -- "-P INPUT DROP\n-A INPUT -p tcp -j ACCEPT\n";; *) printf -- "-P INPUT DROP\n-A INPUT -p tcp -j ACCEPT\n";; esac'
run net-firewall; is "a rule that lets all of TCP in" look "1 rules of iptables let everything in"

# ---- SSH
fresh; run harden-ssh
is "old MACs in the default list" look "Old MACs are offered: umac-64-etm@openssh.com, hmac-sha1-etm@openssh.com, umac-64@openssh.com, hmac-sha1"
is "and no old cipher" pass "No old cipher is offered"
sed -i 's/^macs .*/macs hmac-sha2-512-etm@openssh.com/; s/^ciphers .*/ciphers aes256-ctr,3des-cbc/' "${work}/root/usr/local/bin/sshd"; run harden-ssh
is "MACs that are all new" pass "No old MAC is offered"
is "an old cipher by its name" look "Old ciphers are offered: 3des-cbc"
sed -i 's/^permitrootlogin .*/permitrootlogin yes/' "${work}/root/usr/local/bin/sshd"; run harden-linux
is "root is asked of the server, not of the file" look "Direct root SSH login may be permitted"

# ---- a long list, with what is looked for at its beginning
fresh; answers lsmod 'echo "squashfs 94208 3"; for i in {1..3000}; do echo "module_${i} 16384 0"; done'; run harden-kernel
is "a loaded module is found in a long list" look "Module 'squashfs' is loaded, consider blacklisting"
is "and one that is not there is not" pass "Module 'cramfs' is not loaded"

# ---- the cloud
fresh; run cloud-audit
is "a bucket with no block" look "[AWS] S3 bucket 'shop-photos' has NO public access block"
is "a bucket with all four switches on" pass "[AWS] S3 bucket 'shop-invoices' has public access blocked"
is "a bucket whose policies are not blocked" look "[AWS] S3 bucket 'shop-backups' may allow public access"
is "a security group by its name" look "[AWS] Security groups open to 0.0.0.0/0: sg-0b7e (web)"
run cloud-iam
is "every user is asked about on its own" look "[AWS] Users without MFA: deploy, reports"
is "a policy that allows everything, in a list" look "[AWS] Policies that allow every action: everything"
is "a password nobody used for 90 days" look "[AWS] Stale credentials (90+ days): reports"
run cloud-network; is "a listener without encryption" look "[AWS] HTTP listeners found"
sed -i 's/^    "rds describe-db-instances"\*) ;;/    "rds describe-db-instances"*) none AccessDenied ;;/' "${work}/root/usr/local/bin/aws"; run cloud-audit
is "a refused question is said" look "The account refused 1 of the questions, so a pass here proves less than it says: aws rds describe-db-instances"
run cloud-network; silent "and is not carried into the next module" "refused"
answers az 'case "$*" in "account show"*) echo "{}";; "storage account list"*) printf "shopfiles\ttrue\n";; "network nsg list --query [?securityRules"*) echo "open-to-all";; esac'; run cloud-audit
is "a network group in Azure" look "[Azure] NSGs that let anyone in: open-to-all"
answers az 'case "$*" in "account show"*) echo "{}";; esac'; run cloud-audit
is "and none" pass "[Azure] No overly permissive NSG rules detected"
answers aws 'exit 255'; run cloud-iam; is "a command that is not signed in" look "aws is installed and not signed in"

# ---- network, incident, containers
fresh; run net-dns -t shop.example
is "a refused zone transfer" pass "Zone transfers properly restricted"
sed -i "s/echo '; Transfer failed.'/echo 'shop.example. 3600 IN SOA ns1.shop.example.'/" "${work}/root/usr/local/bin/dig"; run net-dns -t shop.example
is "a zone that anyone can copy" look "Zone transfer possible from ns1.shop.example."
answers hostname '[[ "${1:-}" == -d ]] || echo shop-1'; run net-dns; is "no domain to look at" stop "Name a domain with -t"
fresh; run ir-connections
says "a port nobody expects" "198.51.100.77:4444"
if sed -n '/no usual port/,/DNS server/p' <<< "${said}" | grep -q ":443\|:22 "; then ok "and no usual one beside it" no; else ok "and no usual one beside it" yes; fi
run container-docker; is "a container is judged by its user, not by its name" look "Containers running as root: 1"
run ir-persistence; is "the profiles are judged on their own" pass "No suspicious shell profile entries"
run log-audit; is "no auditd" stop "auditd is not installed"

# ---- TLS, against a server that runs here for the test
mkdir "${work}/tls"; openssl req -x509 -newkey rsa:2048 -nodes -days 20 -subj "/CN=shop.example" -keyout "${work}/tls/key" -out "${work}/tls/cert" 2>/dev/null
port=$((20000 + RANDOM % 20000)); openssl s_server -accept "127.0.0.1:${port}" -cert "${work}/tls/cert" -key "${work}/tls/key" -tls1_2 -quiet > /dev/null 2>&1 & server=$!
sleep 1; run net-tls -t "shop.example:${port}"; kill "${server}"; wait "${server}" 2>/dev/null
is "a certificate that ends soon" look "Certificate expires in 19 days"
is "TLS 1.2 is spoken" pass "The server speaks TLS 1.2"
is "TLS 1.3 is not" look "The server does not speak TLS 1.3"

# ---- reports
run comply-cis -f json -o /tmp/cis.json
if jq -e '.module == "comply-cis" and .passed == 4 and .to_look_at == 4 and (.results | length) == 8' "${work}/root/tmp/cis.json" > /dev/null; then ok "the report in JSON" yes; else ok "the report in JSON" no; fi
says "and its score on the screen" "4 of 8 passed, 50%"

echo "${passed} passed, ${failed} failed"
[[ ${failed} -eq 0 ]]
