# Create a Proxmox API key for Terraform


### Create a Proxmox Service Account (user) for Terraform authentication
>(REFERENCE: 
> - [https://austinsnerdythings.com/2021/09/01/how-to-deploy-vms-in-proxmox-with-terraform/](https://austinsnerdythings.com/2021/09/01/how-to-deploy-vms-in-proxmox-with-terraform/))

First, we will set up a service account user in Proxmox to allow Terraform to provision resources from the Proxmox cluster.

From the Proxmox UI, go to:
- `Datacenter` 

Next from the main window (left-hand side menu) select the following:
- `Permissions` -> `Users`

Click the `Add` button:
- **User name**: In my case, I will be using `tf-service-acct`
- **Realm**: Select `Linux PAM Standard Authentication`
- Click the `Add` button.

### Create an API key for the Proxmox service account
Again, from the Proxmox UI, go to:
From the Proxmox UI, go to:
- `Datacenter`

Next from the main window (left-hand side menu) select the following:
- `Permissions` -> `API Tokens`

Click the `Add` button:
- **User**: In my case, I will be selecting `tf-service-acct` from the previous step
- **Token ID**: You can enter anything here. I will use `secret-proxmox-token`
- **Privilege Separation**: `Unchecked`
- Click the `Add` button.

A token ID and secret will be generated, an example of this would be something like:
- Token ID: `tf-service-acct@pam!secret-proxmox-token`
- Secret: `5662626e-b7b9-4ccc-a198-8fa73c486e6f`

>(IMPORTANT!!!!! Save this secret, as it will not appear again.)

### Add Permissions to the User
Again, from the Proxmox UI, go to:
From the Proxmox UI, go to:
- `Datacenter`

Next from the main window (left-hand side menu) select the following:
- `Permissions`

Click the `Add` -> `User Permission` button:
- **Path**: `/`
- **User**: Select the user you just created. I will use `tf-service-acct@pam`
- **Role**: `Administrator`
- Click the `Add` button.

You can also make things more granular by specifying a specific role, like this:

Click the `Add` -> `User Permission` button:
- **Path**: `/`
- **User**: Select the user you just created. I will use `tf-service-acct@pam`
- **Role**: `PVEVMAdmin`
- Click the `Add` button.

Create another permission for Storage:

Click the `Add` -> `User Permission` button:
- **Path**: `/storage/local-lvm`
- **User**: Select the user you just created. I will use `tf-service-acct@pam`
- **Role**: `Administrator`
- Click the `Add` button.

Repeat this process for any other Proxmox resource paths that you will need access to.
