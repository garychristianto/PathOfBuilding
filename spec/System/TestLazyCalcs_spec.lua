-- Pins the contract for the deferred (lazy) calc passes on CalcsTab.
-- BuildOutput runs only the MAIN pass; the CALCS pass and the two calculator
-- base passes are built on first read and reused until the next BuildOutput.
describe("TestLazyCalcs", function()
	before_each(function()
		newBuild()
	end)

	-- Counts buildOutput calls for one mode only: BuildOutput itself issues the
	-- MAIN call, which would otherwise pollute the count.
	local function countingBuildOutput(calcsTab, mode, fn)
		local real = calcsTab.calcs.buildOutput
		local calls = 0
		calcsTab.calcs.buildOutput = function(b, m, ...)
			if m == mode then calls = calls + 1 end
			return real(b, m, ...)
		end
		local ok, err = pcall(fn)
		calcsTab.calcs.buildOutput = real
		if not ok then error(err) end
		return calls
	end

	it("runs only the MAIN pass during BuildOutput", function()
		local calcsTab = build.calcsTab
		local modes = {}
		local real = calcsTab.calcs.buildOutput
		calcsTab.calcs.buildOutput = function(b, m, ...)
			table.insert(modes, m)
			return real(b, m, ...)
		end
		calcsTab:BuildOutput()
		calcsTab.calcs.buildOutput = real

		assert.are.same({ "MAIN" }, modes)
		-- negative case: MAIN must still be eager
		assert.is_not_nil(calcsTab.mainEnv)
		assert.is_not_nil(calcsTab.mainOutput)
	end)

	it("builds the CALCS pass once per BuildOutput, on demand", function()
		local calcsTab = build.calcsTab
		calcsTab:BuildOutput()

		local first
		local calls = countingBuildOutput(calcsTab, "CALCS", function()
			first = calcsTab:GetCalcsEnv()
			calcsTab:GetCalcsEnv()
			calcsTab:GetCalcsOutput()
		end)
		assert.are.equals(1, calls)
		assert.is_not_nil(first)
		assert.are.equals(first, calcsTab:GetCalcsEnv())

		-- negative case: a rebuild must invalidate, never serve the stale env
		local third
		local recalls = countingBuildOutput(calcsTab, "CALCS", function()
			calcsTab:BuildOutput()
			third = calcsTab:GetCalcsEnv()
		end)
		assert.are.equals(1, recalls)
		assert.are_not.equals(first, third)
	end)

	it("reuses both calculators until the next BuildOutput", function()
		local calcsTab = build.calcsTab
		calcsTab:BuildOutput()

		local misc = calcsTab:GetMiscCalculator()
		local node = calcsTab:GetNodeCalculator()
		assert.are.equals("function", type(misc))
		assert.are.equals("function", type(node))
		assert.are.equals(misc, calcsTab:GetMiscCalculator())
		assert.are.equals(node, calcsTab:GetNodeCalculator())

		-- negative case: rebuilding must hand back fresh calculators
		calcsTab:BuildOutput()
		assert.are_not.equals(misc, calcsTab:GetMiscCalculator())
		assert.are_not.equals(node, calcsTab:GetNodeCalculator())
	end)

	it("still primes finalModList on every node during BuildOutput", function()
		build.calcsTab:BuildOutput()
		local total, primed = 0, 0
		for _, node in pairs(build.spec.nodes) do
			total = total + 1
			if node.finalModList then primed = primed + 1 end
		end
		assert.is_true(total > 0)
		assert.are.equals(total, primed)
	end)
end)
