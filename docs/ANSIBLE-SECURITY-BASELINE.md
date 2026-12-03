# Ansible Ubuntu security baseline

The playbook in ansible/site.yml installs a small baseline: UFW, Fail2ban, unattended security updates and common inspection utilities. It does not enable the firewall or disable password-based SSH by default.

## Prepare the connection

1. Confirm the Multipass instance name and address with multipass list and multipass info.
2. Confirm SSH is enabled and that you can open a second SSH session to the VM.
3. Copy ansible/inventory.ini.example to ansible/inventory.ini and update the IP, username and SSH private-key path.
4. Run a read-only connection check:

~~~bash
cd ansible
ansible devops_lab -m ping
~~~

Ansible runs from the control node and connects to Linux hosts over SSH. The remote host needs Python available. WSL can be used as the control environment when the Multipass VM is reachable over SSH.

## Apply the package and Fail2ban baseline

~~~bash
ansible-playbook site.yml --syntax-check
ansible-playbook site.yml
~~~

The default run installs security packages, enables Fail2ban with an SSH jail, and configures unattended package-list/security updates. It leaves UFW disabled and leaves SSH password authentication unchanged.

## Enable UFW only after choosing the correct management CIDR

Edit group_vars/all.yml. Set enable_ufw=true and populate ssh_allowed_cidrs with the actual administrator CIDR(s) that will connect to the VM. Set open_public_http_https=true only on a public host that should accept HTTP/HTTPS. Then run the playbook and verify SSH access from a second terminal before closing the original session.

Do not guess your public IP/CIDR. If the management source changes, update the firewall allow rule before disconnecting.

## Optional SSH authentication hardening

First confirm a second SSH session works using the intended public key. Then set ssh_public_key_verified=true and harden_ssh=true and run the playbook. It validates sshd configuration before reloading the service.

If key-only access has not been tested, leave harden_ssh=false. Keep a recovery path through the Multipass console while learning.
