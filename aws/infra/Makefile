# Floci-only targets. Real AWS is never driven from this Makefile.
TF_FLOCI := -var-file=local.tfvars

.PHONY: floci-up-check floci-plan floci-apply floci-destroy fmt validate test

floci-up-check:
	curl -sf http://localhost:4566/_localstack/health >/dev/null && echo "Floci is up"

floci-plan: floci-up-check
	terraform plan $(TF_FLOCI)

floci-apply: floci-up-check
	terraform apply -auto-approve $(TF_FLOCI)

floci-destroy: floci-up-check
	terraform destroy -auto-approve $(TF_FLOCI)

fmt:
	terraform fmt -check -recursive

validate:
	terraform init -input=false && terraform validate

test: floci-up-check
	terraform test
