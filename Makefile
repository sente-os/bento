OPAM := opam exec --switch=bento --

.PHONY: setup build test lint

setup:
	@opam switch list --short | grep -qx bento || opam switch create bento --empty -y
	opam repo add open-opam https://github.com/open-opam/opam-repository.git --switch=bento --rank=1
	opam install . --switch=bento --deps-only --with-test --with-dev-setup -y

build:
	$(OPAM) dune build @all

test:
	$(OPAM) dune test --force

lint:
	$(OPAM) dune build @all
	$(OPAM) dune build --profile release @all
	$(OPAM) dune build @fmt
	$(OPAM) litany check
	@version=$$(sed -n 's/.*VERSION=\([^ ]*\).*/\1/p' package/build.sh); \
	grep -qF "version = \"$$version\";" bin/bento.ml \
		|| { echo "bin/bento.ml: About's version is not package/build.sh's, $$version"; exit 1; }
