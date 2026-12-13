PROFILE ?= cka
export PROFILE NAME FORMAT
.PHONY: up status reset start stop addons addon-on addon-off worker2-on worker2-off destroy ssh-cp ssh-w1 ssh-w2 verify
up status reset start stop addons addon-on addon-off worker2-on worker2-off destroy:
	@bash scripts/lab.sh $@
ssh-cp ssh-w1 ssh-w2:
	@bash scripts/ssh.sh $(@:ssh-%=%)
verify:
	@bash scripts/verify.sh

.PHONY: web web-stop web-install
web-install:
	@bash web/install.sh
web:
	@systemctl --user start ks-web
	@echo http://127.0.0.1:8787
web-stop:
	@systemctl --user stop ks-web
