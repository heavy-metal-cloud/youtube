#!/bin/sh
echo "Setting up primary server 1"
k3sup install --host 192.168.3.101 \
--user ubuntu \
--cluster \
--k3s-extra-args "--disable traefik --disable servicelb --node-taint key=value:NoExecute" \
--ssh-key "${MY_SSH_KEY}" \
--tls-san k3s-api-01.heavymetalcloud.lan \
--local-path ~/downstream-kubeconfig.yaml

sleep 10
echo "Setting up additional server: 2"
k3sup join \
--host 192.168.3.102 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--server \
--user ubuntu \
--k3s-extra-args "--disable traefik --disable servicelb --node-taint key=value:NoExecute" \
--ssh-key "${MY_SSH_KEY}" \
--tls-san k3s-api-01.heavymetalcloud.lan

sleep 10
echo "Setting up additional server: 3"
k3sup join \
--host 192.168.3.103 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--server \
--user ubuntu \
--k3s-extra-args "--disable traefik --disable servicelb --node-taint key=value:NoExecute" \
--ssh-key "${MY_SSH_KEY}" \
--tls-san k3s-api-01.heavymetalcloud.lan

sleep 10
echo "Setting up workers"
k3sup join \
--host 192.168.3.110 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--user ubuntu \
--ssh-key "${MY_SSH_KEY}"

sleep 10
k3sup join \
--host 192.168.3.111 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--user ubuntu \
--ssh-key "${MY_SSH_KEY}"

sleep 10
k3sup join \
--host 192.168.3.115 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--user ubuntu \
--ssh-key "${MY_SSH_KEY}" \
--k3s-extra-args '--node-label node-type=high-speed'

sleep 10
k3sup join \
--host 192.168.3.120 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--user ubuntu \
--ssh-key "${MY_SSH_KEY}"

sleep 10
k3sup join \
--host 192.168.3.121 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--user ubuntu \
--ssh-key "${MY_SSH_KEY}"

sleep 10
k3sup join \
--host 192.168.3.125 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--user ubuntu \
--ssh-key "${MY_SSH_KEY}" \
--k3s-extra-args '--node-label node-type=high-speed'

sleep 10
k3sup join \
--host 192.168.3.130 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--user ubuntu \
--ssh-key "${MY_SSH_KEY}"

sleep 10
k3sup join \
--host 192.168.3.131 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--user ubuntu \
--ssh-key "${MY_SSH_KEY}"

sleep 10
k3sup join \
--host 192.168.3.135 \
--server-host 192.168.3.101 \
--server-user ubuntu \
--user ubuntu \
--ssh-key "${MY_SSH_KEY}" \
--k3s-extra-args '--node-label node-type=high-speed'