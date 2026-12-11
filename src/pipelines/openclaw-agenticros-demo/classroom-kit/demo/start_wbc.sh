#!/usr/bin/env bash
# SONIC whole-body-control C++ deploy (OpenVINO; encoder/decoder/planner on NPU), ROS 2 input, auto-stand.
source "$HOME/demo/common.sh"; source "$HOME/demo/env_ros.sh"
export USE_G1_SDK=false
# local patch (not included in this kit): upstream exits the controller when LowState is >500 ms old; one ~0.6 s simulator stall
# was enough to drop the robot (seen 3x in ~25 runs). Sim only - keep the 500 ms default on a real robot.
export SONIC_LOWSTATE_ABSENT_MS="${SONIC_LOWSTATE_ABSENT_MS:-3000}"
cd "$WBC"
exec $(pin "$CPUS_WBC") gear_sonic_deploy/deploy.sh sim --auto-deploy --input-type ros2 --auto-stand --domain-id "$ROS_DOMAIN_ID" \
  --decoder-file "$HOME/models/sonic/g1_dyn_decoder.onnx" \
  --encoder-file "$HOME/models/sonic/g1_all_encoders.onnx" \
  --obs-config "${WBC_OBS_CONFIG:-policy/manipulation_base/observation_config.yaml}"
