# Terraform inventory for the existing Multipass VM

This module starts with a read-only Terraform data source. It inspects an existing Multipass instance and does not create, resize, stop or delete it.

## Prerequisites

- Terraform 1.6 or later.
- Multipass installed and its daemon reachable from the same Windows/WSL environment where Terraform is run.
- The existing VM is running or otherwise available to Multipass.

## Inspect the existing VM

From PowerShell or a terminal where the Multipass CLI works:

~~~bash
multipass list
~~~

Copy the exact instance name into terraform.tfvars:

~~~bash
cp terraform.tfvars.example terraform.tfvars
~~~

Edit terraform.tfvars, then run:

~~~bash
terraform init
terraform plan
terraform output
~~~

The data source reports VM state, IP addresses, Ubuntu release, CPU, memory and disk allocation. It does not change the instance.

## Optional lifecycle adoption

The example file adopt-existing-instance.tf.example demonstrates a protected resource definition for a 4-CPU / 6-GB / 40-GB Ubuntu VM. It is not loaded by Terraform because of the .example suffix.

Only copy it to a .tf file if you want Terraform to manage the existing VM. Import the exact Multipass instance name, inspect the entire plan and do not apply if it proposes replacement or deletion. The resource uses prevent_destroy as an additional guard. Image, name and cloud-init changes can force replacement depending on provider state.

Never commit terraform.tfvars, state files, plan files or provider credentials.
