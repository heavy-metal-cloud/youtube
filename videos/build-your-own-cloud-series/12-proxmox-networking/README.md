# Networking for Proxmox with Ceph
This document walks through the different networks used by Cephs and the process
of setting up three networks (requiring 3 Network inferface Cards (NIC)s. )

Check out my YouTube Channel for more videos and content!
- [https://www.youtube.com/@HeavyMetalCloud](https://www.youtube.com/@HeavyMetalCloud)

>(NOTE: There are Four different network types and even more than four NICs could be used, but
> for my cluster, I will just be using 3 NICs)

## Network Types
### Corosync Network - Proxmox Cluster / Heartbeat
>(IMPORTANT!!! If this network gets saturated and the keep-alive can't be sent, you could potentially lose a node
> temporarily. If at all possible try to isolate this network, or at least keep it off the Ceph Cluster network!)

This is a network that is sensitive to latency but doesn't require a lot of bandwidth.
It's used to send the keep-alive requests between the nodes.

- Ports - 5405-5412 UDP
- Doesn't require a Gateway address and can be an isolated network (recommended!)

### Ceph Public Network - Client / Front-side network
This is the network used to communicate between VM's and teh Ceph OSDs and for read/write data
operations.

### Ceph Cluster Network - Replication / Back-side Network
>(NOTE: If possible put this on a fast (10 GBe+) network that is isolated from everything else.)
This network is used for Ceph OSD-to-OSD data replication, recovery, back-filling, and heartbeats.

When an OSD goes offline, this network could become saturated as the OSD's try to rebuild and rebalance
the data.

- Doesn't require a Gateway address and can be an isolated network (recommended!)

### Proxmox Management / GUI Network
This is the network that managed the web interface and API calls, along with Administrative tasks.

- Ports - 8006, 22

### VM Migration and Live Migration Network
>(NOTE: This is usually shared on the Ceph Public or Proxmox Management Networks. Although, it can
> be isolated if you move VMs frequently)

This is the network used to move Virtual Machines between nodes.

### VM Guest / Application Network
>(NOTE: This network usually leverages the underlying Linux Bridges or OVS Networks and doesn't require a
physical network like the first four (maybe five) options.)

These are the virtual networks used by your Virtual Machines and containers.

## Cluster Set Up
My Proxmox cluster uses ceph and has three nodes, running on Minisforums mini computers. These
computers have the following features:

- 2 - SFP+ adapters that allow 10GBe interface cards
- 2 - 2.5 GB ethernet ports
- PCIe adapter to allow for additional NICs

For my setup, I will use 3 physical networks with the following configuration:

### Network 1 - Proxmox Management, Ceph Public Network, VM Migration network
>(NOTE: The SFP+ ports are close to each other on the servers, so I'm going with Twinax
> cable to keep the power use and heat down. I will use Twinax for both SFP+ ports)

This is the primary network and is essentially used for everything **except** for OSD-to-OSD ceph cluster and Corosync
traffic.

I will use one of the SFP+ ports with 10 GBe Twinax cable going into a 10 GBe
switch which has uplinks to other switches in the same subnet.

This network will be able to reach out to the Public Internet via an Internet Gateway.

- IP Network:  192.168.3.0/24   (192.168.3.4 - 192.168.3.6)
- Gateway Address: 192.168.3.1

### Network 2 - Ceph Cluster Network
>(NOTE: The SFP+ ports are close to each other on the servers, so I'm going with Twinax
> cable to keep the power use and heat down. I will use Twinax for both SFP+ ports)

I will use one of the SFP+ ports with 10 GBe Twinax cable going into a dedicated 10 GBe
switch for this network.

- IP Network:  10.10.10.0/24   (10.10.10.11 - 10.10.10.13)
- Gateway Address: None (isolated network)

### Network 3 - Corosync network
I will use one of my 2.5 GBe ports for this network, backed by an inexpensive 1 Gbe switch.

- IP Network:  10.10.20.0/24   (10.10.20.11 - 10.10.20.13)
- Gateway Address: None (isolated network)


## Configuration and Set up
### Update the NIC interfaces

Update the `/etc/network/interfaces` file on each node.

Use the [networking-configs/](networking-configs/) files as a reference. For example:
```shell
# ...

# Network 3: Corosync Network (Raw interface, no bridge)
auto nic0
iface nic0 inet static
        address 10.10.20.11/24
        
# ...
```

To update the NICs run the following command:

```shell
ifup <NIC_INTERFACE_ID>
## For example:
ifup nic0
ifup nic3
```

### Bind Ceph Replication to the Ceph Cluster Network
This will be "Network 2" in my case, using the 10 GBe isolated network.

From a shell in any proxmox node, open this file:

```shell
vi /etc/pve/ceph.conf
```

Locate the `[global]` section and modify the following lines:

``` 
[global]
...
public_network = 192.168.3.0/24
cluster_network = 10.10.10.0/24
```

Once you save and close this file, it will synchronize across all nodes automatically.

Next, you will have to restart the OSD service on each node, by running the following
on **each** node:

```shell
systemctl restart ceph-osd.target
```

### Setup an isolated Corosync Network
In any node, open the following file:

```shell
vi /etc/pve/corosync.conf
```

>(IMPORTANT!!!! You will have to increment the `config-version` parameter in the `totem` block
> for the change to take effect.)

```
totem {
  cluster_name: your-cluster-name
  config_version: 3           # Increment this value by 1 from its current setting
  interface {
    linknumber: 0
  }
  interface {
    linknumber: 1
  }
  ip_version: ipv4
  secauth: on
  version: 2
}

nodelist {
  node {
    name: pve-node1
    nodeid: 1
    ring0_addr: 192.168.3.4
    ring1_addr: 10.10.20.11
  }
  node {
    name: pve-node2
    nodeid: 2
    ring0_addr: 192.168.3.5
    ring1_addr: 10.10.20.12
  }
  node {
    name: pve-node3
    nodeid: 3
    ring0_addr: 192.168.3.6
    ring1_addr: 10.10.20.13
  }
}
```

Saving the file will automatically sync it with all the nodes and restart Corosync.

### Pin the VM Migration traffic to Network 1 (the primary network)
Prevent heavy VM migrations from accidentally overflowing onto the 1 GbE Corosync link.

From the Proxmox Web GUI, select the following menu items:

**Datacenter** -> **Options** -> **Migrations Settings**

Edit the `Network` setting with the subnet for Network 1:
``` 
192.168.3.0/24
```
Save the settings.

## Troublehsooting
### View Corosync status
Run the following commands to view Corosync status and statistics:
```shell
corosync-cfgtool -s
corosync-quorumtool -s
pvecm status
```

### My NIC is showing as `Down` even though it's plugged into a switch
>(NOTE: This assumes everything is connected with the proper cabling. You should
> check basic connectivity first)

You might have to administratively turn up the NIC adapter to bring it into an `UP` state.
From a shell, run the following commands:

```shell
ip link show

# Next, find the NIC interface name that is currently in a "Down" state
# For example, we'll use `nic1` in my case

ip link set dev <interface_name> up
# For example:
ip link set dev nic1 up

# Now check the link again to ensure it's in an `Up` state. You should also
# see the active LED indicators on your NIC and switch glowing now.
ip link show
```

As an optional step, you can check the speed of the link using the following command:
```shell
ethtool <interface_name> | grep Speed
# for example
ethtool nic1 | grep Speed
```