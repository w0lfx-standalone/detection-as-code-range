.PHONY: up provision test destroy ci-run

up:
	cd terraform && terraform init -upgrade && terraform apply -auto-approve
	@echo "Waiting 20s for Cloud-Init SSH readiness..."
	@sleep 20

provision:
	cd ansible && ansible-playbook site.yml

test:
	pytest -v tests/test_detections.py --junitxml=results.xml

destroy:
	cd terraform && terraform destroy -auto-approve

ci-run:
	$(MAKE) up
	$(MAKE) provision
	$(MAKE) test || ( $(MAKE) destroy && exit 1 )
	$(MAKE) destroy
