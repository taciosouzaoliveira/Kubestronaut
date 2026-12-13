PROFILE ?= cka
export PROFILE NAME FORMAT
.PHONY: up status reset start stop addons addon-on addon-off worker2-on worker2-off destroy ssh-cp ssh-w1 ssh-w2 verify
up status reset start stop addons addon-on addon-off worker2-on worker2-off destroy:
	@bash scripts/lab.sh $@
ssh-cp ssh-w1 ssh-w2:
	@bash scripts/ssh.sh $(@:ssh-%=%)
verify:
	@bash scripts/verify.sh
