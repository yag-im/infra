# Prerequisite

K8S is up and running in respective env.

    cd /workspaces/infra/scripts

# Appstor

## Build appstor image

Provisions a VM of the specified flavor (temporarly), runs an Ansible playbook to configure it, then snapshots the 
result into a reusable machine image.

    ./build_appstor_image.sh dev us-east-1

## Add new appstor nodes

    NODE_INDEX=0 ./add_appstor.sh dev us-east-1
    NODE_INDEX=1 ./add_appstor.sh dev us-east-1
    NODE_INDEX=0 ./add_appstor.sh dev us-west-1

## Init master appstor node

Note: bastion host should be up and running in k8s for ssh connection

    ./init_appstor_master.sh dev

# Jukebox

## Build jukebox image

Provisions a VM of the specified flavor (temporarly), runs an Ansible playbook to configure it, then snapshots the 
result into a reusable machine image.

    ./build_jukebox_image.sh dev us-east-1

## Add a new jukebox node

    # NOTE: duplicate indexes would cause errors; index 0 can be taken by a dedicated server instance
    NODE_INDEX=1 ./add_jukebox.sh dev us-east-1

# K8S dashboard (Headlamp)

Starts a detached local auth proxy (`headlamp_auth_proxy.js`: runs `kubectl port-forward` and injects the
access token into every request, so no login/token paste is needed) and opens http://localhost:8480 in the
host browser. Reused on subsequent runs; only same-origin requests from that page are proxied. A stale headlamp
port-forward/proxy (e.g. manual `kubectl port-forward`, or another env's proxy) holding the port is stopped
automatically; any other process on the port is left alone and reported.

    ./open_headlamp.sh prod
    LOCAL_PORT=8490 ./open_headlamp.sh dev

Stop it with `kill $(cat /tmp/headlamp-proxy-<env>.pid)`.

# Cleanup

## Remove node

    DELETE_VOLUME=false ./rm_node.sh dev us-east-1 <server-id>
