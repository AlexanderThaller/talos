@_default:
    @just --list

# Step1 - Generate the secrets, config and apply the control plane configuration
bootstrap-step1: bootstrap-gen_secrets bootstrap-gen_config bootstrap-set-endpoint bootstrap-apply

# Step2 - Bootstrap the control plane nodes and generate the kubeconfig file
bootstrap-step2: bootstrap-bootstrap-nodes bootstrap-kubeconfig

# Step3 - Bootstrap tailscale config (optional)
bootstrap-step3: apply-tailscale

# Step3 - Bootstrap prometheus crd and install cilum
bootstrap-step4: apply-bootstrap install-cilium

bootstrap-gen_secrets:
    talosctl gen secrets -o secrets.yaml

bootstrap-gen_config:
    talosctl gen config \
      --with-secrets secrets.yaml \
      "${CLUSTER_NAME}" \
      "https://${ENDPOINT}:6443" \
      --config-patch @patch.yaml \
      --install-image=factory.talos.dev/hcloud-installer/ce4c980550dd2ab1b17bbf2b08801c7eb59418eafe8f279833297925d67c7515:v1.12.7

bootstrap-apply config="controlplane.yaml":
    talosctl apply-config \
      --insecure \
      --file "{{ config }}" \
      --nodes "${CONTROL_PLANE_IP}"

bootstrap-get-links:
    talosctl \
      --nodes "${CONTROL_PLANE_IP}" \
      get links \
      --insecure

bootstrap-get-addresses:
    talosctl \
      --nodes "${CONTROL_PLANE_IP}" \
      get addresses \
      --insecure

bootstrap-get-disks:
    talosctl \
      --nodes "${CONTROL_PLANE_IP}" \
      get disks \
      --insecure

bootstrap-set-endpoint:
    talosctl config \
      endpoint "${CONTROL_PLANE_IP}"
    talosctl config \
      node "${CONTROL_PLANE_IP}"

bootstrap-bootstrap-nodes:
    talosctl bootstrap \
      --nodes "${CONTROL_PLANE_IP}"

bootstrap-kubeconfig:
    talosctl kubeconfig \
      kubeconfig \
      --nodes "${CONTROL_PLANE_IP}"

fetch-tigera-operator:
    wget https://docs.tigera.io/calico/latest/manifests/tigera-operator.yaml -O tigera-operator.yaml

apply-tigera-operator:
    kubectl apply -f tigera-operator.yaml

apply-calico-cni-config:
    kubectl apply -f calico-cni-config.yaml

gen_config:
    talosctl gen config \
      --with-secrets secrets.yaml \
      "${CLUSTER_NAME}" \
      "https://${ENDPOINT}:6443" \
      --config-patch @patch.yaml \
      --output-types controlplane,worker \
      --force \
      --install-image=factory.talos.dev/hcloud-installer/ce4c980550dd2ab1b17bbf2b08801c7eb59418eafe8f279833297925d67c7515:v1.12.7

apply_config:
    talosctl apply-config \
      --file controlplane.yaml \
      --nodes "${CONTROL_PLANE_IP}"

_cilium command:
    cilium-cli {{ command }} \
        --set ipam.mode=kubernetes \
        --set ipv4.enabled=true \
        --set ipv6.enabled=true \
        --set k8s.requireIPv4PodCIDR=true \
        --set k8s.requireIPv6PodCIDR=true \
        --set kubeProxyReplacement=true \
        --set securityContext.capabilities.ciliumAgent="{CHOWN,KILL,NET_ADMIN,NET_RAW,IPC_LOCK,SYS_ADMIN,SYS_RESOURCE,DAC_OVERRIDE,FOWNER,SETGID,SETUID}" \
        --set securityContext.capabilities.cleanCiliumState="{NET_ADMIN,SYS_ADMIN,SYS_RESOURCE}" \
        --set cgroup.autoMount.enabled=false \
        --set cgroup.hostRoot=/sys/fs/cgroup \
        --set k8sServiceHost=localhost \
        --set k8sServicePort=7445 \
        --set=gatewayAPI.enabled=true \
        --set=gatewayAPI.enableAlpn=true \
        --set=gatewayAPI.enableAppProtocol=true \
        --set=gatewayAPI.hostNetwork.enabled=true \
        --set=gatewayAPI.enableProxyProtocol=true \
        --set hubble.relay.enabled=true \
        --set hubble.ui.enabled=true \
        --set authentication.mutual.spire.enabled=true \
        --set authentication.mutual.spire.install.enabled=true \
        --set authentication.enabled=true \
        --set prometheus.enabled=true \
        --set operator.prometheus.enabled=true \
        --set prometheus.serviceMonitor.enabled=true \
        --set operator.prometheus.serviceMonitor.enabled=true \
        --set envoy.prometheus.serviceMonitor.enabled=true \
        --set hubble.metrics.enableOpenMetrics=true \
        --set hubble.metrics.enabled="{dns,drop,tcp,flow,port-distribution,icmp,httpV2:exemplars=true;labelsContext=source_ip\,source_namespace\,source_workload\,destination_ip\,destination_namespace\,destination_workload\,traffic_direction}" \
        --set hubble.metrics.serviceMonitor.enabled=true

    kubectl label namespace kube-system monitoring=infrastructure || true
    kubectl label namespaces cilium-spire pod-security.kubernetes.io/enforce=privileged || true

apply-tailscale:
    @just apply-patch "${CONTROL_PLANE_IP}" "tailscale"

apply-bootstrap:
    kubectl apply -k bootstrap/

install-cilium:
    @just _cilium install

upgrade-cilium:
    @just _cilium upgrade

upgrade-cilium-dry-run:
    @just _cilium "upgrade --dry-run"

upgrade:
    talosctl upgrade \
      --nodes "${CONTROL_PLANE_IP}" \
      --stage \
      --wait \
      --debug \
      --image factory.talos.dev/hcloud-installer/ce4c980550dd2ab1b17bbf2b08801c7eb59418eafe8f279833297925d67c7515:v1.12.7

dmesg:
    talosctl \
      --nodes "${CONTROL_PLANE_IP}" \
      dmesg \
      --follow

get-machineconfigs:
    talosctl get machineconfig -n 178.105.64.245 -o yaml | yq -r '.spec' > machines/control-plane/talos-dv4-lc2.yaml

apply-machineconfigs:
    talosctl \
      apply \
      --nodes "100.64.0.19" \
      machineconfig \
      --file machines/talos-w8m-7o5.yaml

    talosctl \
      apply \
      --nodes "100.64.0.21" \
      machineconfig \
      --file machines/talos-9f9-ph1.yaml

upgrade-talos-image nodeip:
    talosctl \
      patch \
      --nodes "{{ nodeip }}" \
      machineconfig \
      --patch patches/@patch-installer.yaml

    talosctl \
      upgrade \
      --nodes "{{ nodeip }}" \
      --wait \
      --image factory.talos.dev/hcloud-installer/ce4c980550dd2ab1b17bbf2b08801c7eb59418eafe8f279833297925d67c7515:v1.12.7

apply-patch nodeip patch:
    talosctl \
      patch \
      --nodes "{{ nodeip }}" \
      machineconfig \
      --patch "patches/@{{ patch }}.yaml"
