# Repeatable Debian Installation Guide for Unraid

## Prerequisites

We begin with the host device.

- Ensure your Mac is at least updated to 27.3.
- If you do not currently have a post-quantum SSHkey, create one.

```sh
ssh-keygen -t mldsa44-ed25519
```

- Set a memorable and long passphrase.
- Add to/confirm your SSH config has:

```sh
Host *
    AddKeysToAgent yes
    UseKeychain yes

    # If you can:

    IdentityFile ~/.ssh/id_mldsa44_ed25519
```

> Use the default `id_`-prefixed key, as SSH keys identify the client, not the server.

## Use defaults with some changes

- Set the usual mandatory fields: name, description, ISO, memory, and disk size.
- Set the BIOS to OVMP TPM.
- Set CPU pinning as desired.
- Set USB Controller to 3.0 (qemu).
- Set the network interface (e.g., `br.50`).
- Set the console protocol to SPICE.

> For setup, ensure SPICE is enabled (Virtual GPU).

## Blast through the first easy bits

- Start installation and connect via SPICE console.
- Leave domain name blank once you get to it.
- Set whatever root password you want; you will delete it later.
- Use "user" for your name and "user" for your username.
- Use an actual good password for your user.

## Perform graphical installation before first boot

- Select the "encrypted LVM" option
- Select a single partition
- Select "yes" and begin

> I don't recommend doing more than one VM like this at a time unless you want to max out your CPU.

- Set your encrpytion passphrase to something secure and memorable once it's done.
- Use whatever guided partitioning defaults are already filled out.
- Finish partitioning by hitting continue on that screen.
- Select "yes" to confirm the screen afterwards.

> Again, best to do this one VM at a time if you're setting up more than one at a time.

- Select "no" when scanning the ISO image.
- Then go through the rest at speed.

> One more long install process so let that run one at a time one final time.

- Don't participate in the popularity contest.
- Check only standard system utilities and the SSH server.

## First boot and SSH

- Do another boot and ensure you can log into your main user.

```sh
ssh-copy-id -i id_mldsa44_ed25519 user@<server_ip>
ssh user@<server_ip>
su -
apt install sudo
usermod -aG sudo user
```

- Install backports to ensure openssh-server can support post-quantum keys.

```sh
echo "deb http://deb.debian.org/debian trixie-backports main" | \
    sudo tee /etc/apt/sources.list.d/backports.list
sudo apt update
sudo apt install -y -t trixie-backports openssh-server openssh-client
```

- Allow vTPM to automatically login without typing in the passphrase.

```sh
sudo apt update
sudo apt install clevis clevis-luks clevis-tpm2 clevis-initramfs tpm2-tools
```

Find the crypto_LUKS partition, probably `/dev/vda3`.

```sh
lsblk -f
sudo clevis luks bind -d /dev/vda3 tpm2 '{"pcr_bank":"sha256","pcr_ids":"7"}'
sudo update-initramfs -u -k all
```

- Stop the VM.
- Edit the template to remove the virtual GPU and mounted ISO.
- Start the VM again, and verify a passphrase is not needed.

## Second boot and hardening/best practices

- SSH into the box:

```sh
ssh -i user@<server_ip>
```

- Run this script:

```sh
# Set default port from 22 to 5022.
sudo sed -i -E 's/^#?Port .*/Port 5022/' /etc/ssh/sshd_config
# Install ufw and allow 80, 443, and 5022.
sudo apt update
sudo apt install --yes ufw
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw allow 5022/tcp
# Remove root login, passworded auth.
sudo tee /etc/ssh/sshd_config.d/00-hardening.conf >/dev/null <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
EOF
```

- Restart the SSH server and enable the new firewall rules:

```sh
sudo systemctl restart ssh
sudo ufw enable
```

- Verify the changes.

```sh
sudo sshd -T | grep -Ei \
  '^(port|passwordauthentication|kbdinteractiveauthentication|permitrootlogin) '
sudo ss -tlnp | grep -E ':(22|5022)\b'
sudo ufw status
```

...should be:

```txt
port 5022
permitrootlogin no
passwordauthentication no
kbdinteractiveauthentication no
LISTEN 0      128          0.0.0.0:5022      0.0.0.0:*    users:(("sshd",pid=2272,fd=6))
LISTEN 0      128             [::]:5022         [::]:*    users:(("sshd",pid=2272,fd=7))
Status: active

To                         Action      From
--                         ------      ----
80/tcp                     ALLOW       Anywhere
443/tcp                    ALLOW       Anywhere
5022/tcp                   ALLOW       Anywhere
80/tcp (v6)                ALLOW       Anywhere (v6)
443/tcp (v6)               ALLOW       Anywhere (v6)
5022/tcp (v6)              ALLOW       Anywhere (v6)
```

## Bespoke changes

> At this stage, you may choose to use Zed to edit files in your home directory directly. The SSH
> config changes needed for this are up to you to figure out, as they are never tracked in the
> `dotfiles` system.

- Install `unattended-upgrades`:

```sh
sudo apt update
sudo apt install git apt-listchanges unattended-upgrades
```

- Optionally, edit configuration to desired specification:

```sh
sudo vi /etc/apt/apt.conf.d/50unattended-upgrades
```

> The defaults are sane, however.

- Install core configuration using my `dotfiles` system, including prerequisites.

> You should skip this part if this is not a devbox.

Follow the root [README.md](../../README.md) as this changes more often than I want to update this
documentation.

- Install Docker and add main user to group.

It is understood that all of my Debian servers will want to install Docker at some point.

```sh
sudo apt update
sudo apt install ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

sudo tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

sudo apt update
sudo apt install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

- Install Dockhand and Watchtower.

Add a new `docker-compose.yml` file somewhere. I recommend `/srv/dockhand/docker-compose.yml`. You
will need to set `/srv` to be owned by the main `user` user, too.

```sh
sudo chown -R 1000:1000 /srv/
mkdir -p /srv/dockhand/data
vi /srv/dockhand/docker-compose.yml
```

In that file, write:

```yaml
services:
  dockhand:
    image: fnsys/dockhand:latest
    container_name: dockhand
    restart: unless-stopped
    ports:
      - "3000:3000"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - /srv/dockhand/data:/app/data
```

## (Optional) Add encrypted array share

- Ensure Unraid has NFS enabled, then create a new share, `vault-<vm-name>`, with Private NFS and
  a single rule: `<vm-ip>(rw)`.
- In the VM, run:

```sh
sudo apt install -y nfs-common gocryptfs fuse3
sudo mkdir -p /mnt/<whatever-you-want>
```

- Modify `/etc/fstab` with this info:

<!-- markdownlint-disable MD013 -->

```txt
<host-ip>:<host-share> /mnt/<as-above> nfs4 rw,_netdev,noatime,nofail,nfsvers=4.2,hard,timeo=600,retrans=2 0 0
```

<!-- markdownlint-enable MD013 -->

- On the VM, run:

```sh
sudo mount -a
sudo mkdir -p /mnt/<as-above>/cipher /mnt/decrypted
sudo chmod 700 /mnt/<as-above>/cipher
# you don't need to remember this passphrase:
sudo gocryptfs -init /mnt<as-above>/cipher
sudo install -d -m 0700 /etc/gocryptfs
sudo install -m 0400 /dev/null /etc/gocryptfs/crypt.pass
sudo -e /etc/gocryptfs/crypt.pass
```

- Put the passphrase on the first line.
- Create `/etc/systemd/system/gocryptfs-crypt.service`:

<!-- markdownlint-disable MD013 -->

```txt
[Unit]
Description=gocryptfs encrypted share
RequiresMountsFor=/mnt/unraid-crypt
After=network-online.target
Wants=network-online.target
Before=docker.service

[Service]
Type=simple
ExecStart=/usr/bin/gocryptfs -fg -noxattr -allow_other -passfile=/etc/gocryptfs/crypt.pass /mnt/unraid-crypt/cipher /mnt/decrypted
ExecStop=-/usr/bin/fusermount3 -u /mnt/decrypted
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
```

<!-- markdownlint-enable MD013 -->

- Run:

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now gocryptfs-crypt.service
sudo systemctl edit docker.service
```

- Add:

```txt
[Unit]
Requires=gocryptfs-crypt.service
After=gocryptfs-crypt.service
```

This forces Docker to wait for the mount to be ready.

- (Optional) To restart the Docker service, run:

```sh
sudo systemctl restart docker
```

Otherwise, you can simply restart the VM.

### (Optional) Using this from Docker

This is more of a reminder of what to do to ensure you can use this in Docker deployments.

- Create the app directory in the decrypted mount.

```sh
sudo mkdir -p /mnt/decrypted/<app>
```

- Set its owner to the container's user.

```sh
sudo chown -R <uid>:<gid> /mnt/decrypted/<app>
```

- Bind mount as usual.
  - Never use `/mnt/unraid-crypt/cipher` mounts with Docker.
  - Don't run `gocryptfs` inside a container.
