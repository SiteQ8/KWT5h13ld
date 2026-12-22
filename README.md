<!-- logo -->
<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="about/logo-dark.svg">
    <img src="about/logo.svg" height="84" alt="KWT5H13LD">
  </picture>
</p>
<!-- /logo -->

# KWT5H13LD

KWT5H13LD, Kuwait Shield, checks a Linux server, its network and its cloud accounts from the command line. It has 30 modules. Each one reads the settings, says what is in order and what is worth a look, and writes a report. It changes no setting.

It is written in Bash and uses the programs that are already on the server.

## Run it

```bash
git clone https://github.com/SiteQ8/KWT5h13ld.git
cd KWT5h13ld
chmod +x kwt5h13ld.sh

sudo ./kwt5h13ld.sh                                # a menu
sudo ./kwt5h13ld.sh harden-linux                   # one module
./kwt5h13ld.sh net-tls -t server.example:443       # a server on the network
sudo ./kwt5h13ld.sh comply-cis -f json -o cis.json # a report for another program
```

```
Linux hardening

  look  /tmp is not a separate partition
  pass  All world-writable directories have sticky bit
  pass  System is up to date (apt)
  look  Core dumps are not restricted
  pass  ASLR is fully enabled (2)
  pass  /etc/shadow permissions: 640
  look  Direct root SSH login may be permitted

13 of 21 passed, 61%
Report: reports/harden_linux_20261222_132513.txt
```

**pass** means the setting is as it should be. **look** means it may be a gap or a choice you made. **stop** means the module could not go on, and it says why.

`./kwt5h13ld.sh gui` opens a guide to the modules in the browser, and `./kwt5h13ld.sh health` lists the programs that are missing.

## Modules

| Group | Command | What it looks at |
|---|---|---|
| Cloud | `cloud-audit` | Public buckets, open security groups, public databases, audit trail, disk encryption |
| | `cloud-iam` | Root keys, users without MFA, policies that allow everything, old credentials |
| | `cloud-network` | Flow logs, default security groups, public subnets, plain HTTP listeners |
| Hardening | `harden-linux` | Partitions, updates, boot, network settings, file permissions, accounts |
| | `harden-ssh` | 13 settings of the SSH server, host keys, ciphers, MACs, authorized_keys |
| | `harden-kernel` | 16 kernel settings, 11 kernel modules that are rarely needed, the blacklist |
| | `harden-services` | 15 services that are rarely needed, what listens, what runs as root |
| Network | `net-scan` | Interfaces, known hosts and open services on a target or the local subnet |
| | `net-firewall` | ufw, iptables and nftables, default policies, rules that allow everything |
| | `net-dns` | DNSSEC, zone transfer, SPF, DMARC and CAA of a domain |
| | `net-tls` | Certificate, key size, protocol versions and weak ciphers of a server |
| Weaknesses | `vuln-system` | Security updates, SUID files, files anyone can write, files with no owner |
| | `vuln-web` | Six security headers, what the server says about itself, cookie flags |
| | `vuln-deps` | Outdated packages, npm audit, pip-audit |
| Compliance | `comply-cis` | Signs of eight CIS Controls v8.1 |
| | `comply-iso27001` | Signs of five ISO/IEC 27001:2022 controls |
| | `comply-pci` | Signs of six PCI DSS v4.0.1 requirements |
| | `comply-password` | Password age and length, quality module, lockout, empty passwords |
| Logs | `log-auth` | Failed sign-ins and where they come from, root sessions, account changes |
| | `log-syslog` | Errors, full disks, processes killed for memory, crashes |
| | `log-audit` | Failed calls, sign-ins and access to sensitive files, from auditd |
| Incident | `ir-snapshot` | Processes, connections, users, cron and firewall, saved to one file |
| | `ir-processes` | Programs deleted while they run, top consumers, hidden processes |
| | `ir-connections` | Connections, listeners and traffic to unusual ports |
| | `ir-persistence` | Cron, new services, shell profiles, SSH keys, rc.local, LD_PRELOAD |
| Containers | `container-docker` | Daemon settings, containers as root or privileged, socket permissions |
| | `container-k8s` | Pods as root or privileged, network policies, cluster-admin bindings |
| | `container-images` | Images tagged latest, leftovers, Trivy findings |
| Inventory | `asset-inventory` | System, hardware, interfaces, packages and services |
| | `asset-ports` | Listening ports, connections and the process behind each |

`report` puts all the text reports of the folder on one HTML page.

## What it needs

- Root for most modules. Without it files such as `/etc/shadow` stay closed, and the tool reminds you.
- `aws`, `az` or `gcloud`, signed in, and `jq` for the cloud modules. A read-only role is enough, plus the right to create an IAM credential report on AWS. When the account refuses a question the module says so, because an empty answer would read as a pass.
- `openssl`, `curl` and `dig` for the network checks, `nmap` for a full scan, `trivy` for known weaknesses in images.

## Options

| Option | What it does |
|---|---|
| `-t`, `--target` | Server or domain, for `net-scan`, `net-dns`, `net-tls` and `vuln-web` |
| `-o`, `--output` | Where to write the report. It goes to `reports/` if you leave this out |
| `-f`, `--format` | `txt`, `csv` or `json` |
| `-q`, `--quiet` | Leaves the heading out |
| `--no-color` | Plain text |

## Limits

- The compliance modules look for a few signs on one machine. They show where to begin, and they do not measure compliance.
- `comply-pci` finds any 13 to 16 digits in a row, and most of them are not card numbers.
- `vuln-deps` asks the npm registry and PyPI about the packages it finds.
- `ir-snapshot` saves the environment variables, which can carry passwords and keys. The file is readable by its owner only. Keep it safe.
- `net-scan` without a target scans the local subnet. Scan only what you own or have permission to test.

## Tests

```bash
sudo tests/run.sh
```

They run the modules on a made-up server: the files of `tests/server` and commands that answer from saved text, among them an invented AWS account. Your machine is neither read nor changed.

<!-- about -->
## The author and the book

<a href="https://cyberingulf.3li.info/"><img src="about/books-en.webp" width="360" align="right" alt="The two books standing side by side, the English textbook in front and the Arabic reference behind it"></a>

KWT5H13LD is by [Ali AlEnezi](https://3li.info), a senior security architect in Kuwait who leads security architecture at one of the largest financial institutions in the country and chairs cybersecurity risk committees in the financial sector in Kuwait and the Arabian Gulf.

Its information is used to update his textbook, [Cybersecurity in the Gulf](https://cyberingulf.3li.info/). The command that works here on a server is the one that goes into the book, and it is tried again whenever the recommended settings of Linux or SSH change. It adds:

- The difference between a sign that a control is there and proof of compliance (chapter 4, Laws, Regulations, and Standards)
- A working list for hardening a Linux server, with the command that checks each item (chapter 11, Security Architecture in Practice)
- The first things to save from a server when an incident begins (chapter 19, Security Operations, Threat Intelligence and Incident Response)

<br clear="both">

<div dir="rtl">

## عن الأداة والكتاب

<a href="https://gulfcyber.3li.info/"><img src="about/books-ar.webp" width="360" align="left" alt="الكتابان واقفان جنبا إلى جنب، المرجع العربي في الأمام والكتاب الإنجليزي خلفه"></a>

أداة من سطر الأوامر تفحص خادم لينكس وشبكته وحساباته السحابية في 30 وحدة، وتكتب ما يحتاج إلى مراجعة دون أن تغير أي إعداد.

الأداة من إعداد [علي العنزي](https://3li.info)، وهو مهندس وقيادي في أمن المعلومات يقود هندسة الأمن في إحدى كبرى المؤسسات المالية في الكويت، ويرأس لجانا لمخاطر الأمن السيبراني في القطاع المالي في الكويت والخليج العربي.

تستخدم معلومات الأداة في تحديث كتابه [«المرجع الخليجي الشامل في الأمن السيبراني»](https://gulfcyber.3li.info/).

الأمر الذي ينجح هنا على خادم هو الذي ينقل إلى الكتاب، ويعاد تجريبه كلما تغيرت الإعدادات الموصى بها في لينكس أو SSH.

- الفرق بين علامة على تطبيق الضابط ودليل على الالتزام به (الفصل 4، الحوكمة والسياسات والأطر والامتثال)
- قائمة عملية لتحصين خادم لينكس مع الأمر الذي يتحقق من كل بند (الفصل 8، أمن الأنظمة ونقاط النهاية)
- أول ما يحفظ من الخادم حين تبدأ الحادثة (الفصل 15، الاستجابة للحوادث والتحقيق الرقمي)

<br clear="both">

</div>
<!-- /about -->

## License

MIT, see [LICENSE](LICENSE).
