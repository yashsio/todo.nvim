NVIM ?= nvim
LUA ?= lua

.PHONY: test test-core test-ui test-lua lint

test: test-core test-ui

test-core:
	$(NVIM) --headless -u NONE -c 'lua package.path="lua/?.lua;lua/?/init.lua;"..package.path; dofile("tests/run_tests.lua")' -c 'qa!'

test-ui:
	$(NVIM) --headless -u NONE -c 'set rtp+=.' -c 'lua dofile("tests/run_ui_tests.lua")' -c 'qa!'

test-lua:
	$(LUA) tests/run_tests.lua

lint:
	luacheck lua plugin tests
