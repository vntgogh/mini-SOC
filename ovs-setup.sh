#!/bin/bash

# Settings
SWITCH1=switch1

echo "Switches creation..."
ovs-vsctl --may-exist add-br $SWITCH1

echo "Setting MAC addresses..."
ovs-vsctl set bridge $SWITCH1 other-config:hwaddr=00:00:00:00:00:0A

echo "Setting OVS options..."
ovs-vsctl set bridge $SWITCH1 fail_mode=secure
