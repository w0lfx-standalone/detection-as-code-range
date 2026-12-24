.PHONY: bake lint up provision test destroy ci-run

GOLDEN_IMG := /mnt/Fast_data/vm-images/debian-12-range-golden.qcow2
RAW_IMG    := /mnt/Fast_data/vm-images/debian-12-genericcloud-amd64.qcow2
BASE_IMG   := $(if $(wildcard $(GOLDEN_IMG)),$(GOLDEN_IMG),$(RAW_IMG))

bake:
	./scripts/bake.sh

lint:
	cd terraform && terraform validate
	cd ansible && ansible-playbook --syntax-check site.yml
	python3 -m py_compile ansible/inventory.py tests/attacks.py tests/test_detections.py scripts/report.py
	bash -n scripts/bake.sh

up:
	cd terraform && terraform init -upgrade && terraform apply -auto-approve -var="base_image_path=$(BASE_IMG)"
	@echo "waiting 20s for cloud-init ssh readiness..."
	@sleep 20

provision:
	cd ansible && ansible-playbook site.yml

test:
	@pytest -v tests/test_detections.py --junitxml=results.xml; rc=$$?; python3 scripts/report.py; exit $$rc

destroy:
	cd terraform && terraform destroy -auto-approve -var="base_image_path=$(BASE_IMG)"

ci-run:
	$(MAKE) lint
	$(MAKE) up
	$(MAKE) provision
	$(MAKE) test || ( $(MAKE) destroy && exit 1 )
	$(MAKE) destroy
