#!/usr/bin/env bun

/**
 * Compiled Android Native Mutation Engine Benchmark (Kotlin / JVM)
 *
 * Compiles and benchmarks the actual shipped Android template
 * `packages/android/templates/CraftNativeMutation.kt.template` using Gradle and
 * Android's pinned Kotlin compiler against real `org.json.JSONObject` / `JSONArray`:
 *   1. Full-tree `replace(document)` import at 100, 1,000, and 5,000 rows
 *   2. Targeted O(1) `apply(updateNode)` at 100, 1,000, and 5,000 rows
 *   3. Structural `createNode + insertChild + removeNode` and `replaceChildren`
 *      (reorder + subtree drop) on 100 and 1,000 rows
 *   4. Targeted `node(leaf)` vs full `document()` materialization and O(1)
 *      `isSingleNonModalComponentWrapper` vs parent subtree materialization
 *
 * Works cross-platform on macOS, Linux, and Windows whenever Gradle is available.
 */
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join, resolve } from 'node:path'
import { header } from './utils'

const ROOT = resolve(import.meta.dir, '..')

header('Compiled Android Mutation Engine (CraftNativeMutation.kt)')

const gradle = Bun.which('gradle')
if (!gradle) {
  console.log('  Skipping: requires gradle in PATH.\n')
  process.exit(0)
}

const projectGradleTemplate = readFileSync(
  join(ROOT, 'packages/android/templates/build.gradle.kts.project.template'),
  'utf8',
)
const kotlinVersion = projectGradleTemplate.match(/id\("org\.jetbrains\.kotlin\.android"\) version "([\d.]+)"/)?.[1]
if (!kotlinVersion) {
  console.error('Failed to resolve pinned Kotlin version from build.gradle.kts.project.template')
  process.exit(1)
}

const mutationTemplate = readFileSync(
  join(ROOT, 'packages/android/templates/CraftNativeMutation.kt.template'),
  'utf8',
)
const mutationSource = mutationTemplate.replace('package {{PACKAGE_NAME}}', 'package dev.craft.bench')

const kotlinDriver = String.raw`package dev.craft.bench

import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

private data class Stats(
    val p50Us: Double,
    val avgUs: Double,
    val minUs: Double
)

private var blackhole: Long = 0L

private fun measure(
    warmup: Int,
    iterations: Int,
    batchSize: Int = 1,
    setup: () -> Unit = {},
    body: () -> Unit
): Stats {
    for (i in 0 until warmup) {
        setup()
        for (b in 0 until batchSize) body()
    }
    val samples = DoubleArray(iterations)
    var total = 0.0
    for (i in 0 until iterations) {
        setup()
        val start = System.nanoTime()
        for (b in 0 until batchSize) body()
        val elapsedNs = System.nanoTime() - start
        val us = elapsedNs.toDouble() / (1000.0 * batchSize)
        samples[i] = us
        total += us
    }
    samples.sort()
    return Stats(
        p50Us = samples[samples.size / 2],
        avgUs = total / iterations,
        minUs = samples[0]
    )
}

private fun fmtUs(us: Double): String {
    if (us >= 1000.0) return String.format(Locale.US, "%8.2f ms", us / 1000.0)
    return String.format(Locale.US, "%8.2f us", us)
}

private fun printRow(label: String, stats: Stats, note: String = "") {
    val padded = label.padEnd(44, ' ')
    val p50 = fmtUs(stats.p50Us)
    val avg = fmtUs(stats.avgUs)
    val min = fmtUs(stats.minUs)
    val suffix = if (note.isEmpty()) "" else "  ($note)"
    println("  $padded p50 $p50   avg $avg   min $min$suffix")
}

private fun makeNode(
    id: String,
    type: String = "View",
    props: JSONObject = JSONObject(),
    style: JSONObject = JSONObject(),
    events: JSONObject = JSONObject(),
    children: JSONArray = JSONArray()
): JSONObject = JSONObject()
    .put("id", id)
    .put("type", type)
    .put("props", props)
    .put("style", style)
    .put("events", events)
    .put("children", children)

private fun makeListTree(count: Int, rootId: String = "bench-root", withWrapper: Boolean = false): JSONObject {
    val rows = JSONArray()
    for (index in 0 until count) {
        val label = makeNode(
            id = "row-$index-label",
            type = "Text",
            props = JSONObject().put("text", "Item $index"),
            style = JSONObject().put("height", 20),
            children = JSONArray().put("Item $index")
        )
        rows.put(
            makeNode(
                id = "row-$index",
                type = "View",
                style = JSONObject()
                    .put("height", 24)
                    .put("flexDirection", "row")
                    .put("paddingHorizontal", 8),
                children = JSONArray().put(label)
            )
        )
    }
    val listRoot = makeNode(
        id = "list-root",
        type = "View",
        style = JSONObject().put("flexDirection", "column"),
        children = rows
    )
    val content = if (withWrapper) {
        makeNode(
            id = "component-wrapper",
            type = "View",
            props = JSONObject().put("data-stx-component-wrapper", true),
            children = JSONArray().put(listRoot)
        )
    } else {
        listRoot
    }
    return makeNode(
        id = rootId,
        type = "View",
        style = JSONObject().put("flexGrow", 1).put("flexDirection", "column"),
        children = JSONArray().put(content)
    )
}

private fun makeBatchPayload(batchId: String, baseRevision: Int, revision: Int, operations: JSONArray): JSONObject =
    JSONObject()
        .put("version", CRAFT_NATIVE_MUTATION_PROTOCOL_VERSION)
        .put("batchId", batchId)
        .put("baseRevision", baseRevision)
        .put("revision", revision)
        .put("operations", operations)

fun main() {
    // Pre-warm JVM JIT across common code paths so early rows are not penalized by C1/C2 tiering.
    run {
        val warmTree = makeListTree(50)
        val warmDoc = CraftNativeMutationDocument()
        for (i in 0 until 150) {
            warmDoc.replace(warmTree)
        }
        for (i in 1..10000) {
            val res = warmDoc.apply(
                makeBatchPayload(
                    batchId = "w-$i",
                    baseRevision = i - 1,
                    revision = i,
                    operations = JSONArray().put(
                        JSONObject()
                            .put("op", "updateNode")
                            .put("id", "row-49-label")
                            .put(
                                "patch",
                                JSONObject()
                                    .put("props", JSONObject().put("text", "Warm $i"))
                                    .put("children", JSONArray().put("Warm $i"))
                            )
                    )
                )
            )
            blackhole += res.revision
        }
    }

    println("1. Full-tree replace(document) vs targeted apply(updateNode):")
    for (count in intArrayOf(100, 1000, 5000)) {
        val tree = makeListTree(count)
        System.gc()
        val replaceWarmup = if (count >= 5000) 25 else if (count >= 1000) 50 else 150
        val replaceIters = if (count >= 5000) 30 else if (count >= 1000) 80 else 250
        val replaceStats = measure(warmup = replaceWarmup, iterations = replaceIters) {
            val doc = CraftNativeMutationDocument()
            doc.replace(tree)
            blackhole += doc.nodeVersion("bench-root") ?: 0
        }
        printRow("replace(document) $count rows", replaceStats)

        val doc = CraftNativeMutationDocument()
        doc.replace(tree)
        val targetId = "row-" + (count - 1) + "-label"
        var rev = 0
        var payload = JSONObject()
        val mutateStats = measure(
            warmup = 2000,
            iterations = 2000,
            setup = {
                rev += 1
                val text = "Updated $rev"
                payload = makeBatchPayload(
                    batchId = "b-$rev",
                    baseRevision = rev - 1,
                    revision = rev,
                    operations = JSONArray().put(
                        JSONObject()
                            .put("op", "updateNode")
                            .put("id", targetId)
                            .put(
                                "patch",
                                JSONObject()
                                    .put("props", JSONObject().put("text", text))
                                    .put("children", JSONArray().put(text))
                            )
                    )
                )
            }
        ) {
            val res = doc.apply(payload)
            blackhole += res.revision
        }
        check(doc.revision == rev)
        val speedup = String.format(Locale.US, "%.0fx faster than replace", replaceStats.p50Us / maxOf(mutateStats.p50Us, 0.001))
        printRow("apply(updateNode) 1 of $count rows", mutateStats, note = speedup)
    }

    println()
    println("2. Structural mutations (create+insert+remove, replaceChildren):")
    run {
        System.gc()
        val count = 1000
        val tree = makeListTree(count)
        val doc = CraftNativeMutationDocument()
        doc.replace(tree)
        var rev = 0
        var addPayload = JSONObject()
        var rmPayload = JSONObject()
        val structStats = measure(
            warmup = 600,
            iterations = 500,
            setup = {
                rev += 1
                val ephemId = "ephemeral-$rev"
                addPayload = makeBatchPayload(
                    batchId = "add-$rev",
                    baseRevision = rev - 1,
                    revision = rev,
                    operations = JSONArray()
                        .put(
                            JSONObject()
                                .put("op", "createNode")
                                .put("id", ephemId)
                                .put("node", JSONObject().put("type", "Text").put("children", JSONArray().put("Temp")))
                        )
                        .put(
                            JSONObject()
                                .put("op", "insertChild")
                                .put("parentId", "list-root")
                                .put("childId", ephemId)
                                .put("index", count)
                        )
                )
                rev += 1
                rmPayload = makeBatchPayload(
                    batchId = "rm-$rev",
                    baseRevision = rev - 1,
                    revision = rev,
                    operations = JSONArray().put(
                        JSONObject()
                            .put("op", "removeNode")
                            .put("id", ephemId)
                    )
                )
            }
        ) {
            val r1 = doc.apply(addPayload)
            val r2 = doc.apply(rmPayload)
            blackhole += r1.revision + r2.revision
        }
        check(doc.revision == rev)
        printRow("apply(create+insert+remove) 1000 rows", structStats)
    }

    for (count in intArrayOf(100, 1000)) {
        val tree = makeListTree(count)
        val doc = CraftNativeMutationDocument()
        doc.replace(tree)
        val forward = JSONArray()
        val reversed = JSONArray()
        for (i in 0 until count) {
            forward.put("row-$i")
            reversed.put("row-" + (count - 1 - i))
        }
        var rev = 0
        var payload = JSONObject()
        System.gc()
        val warmup = if (count >= 1000) 300 else 600
        val iters = if (count >= 1000) 400 else 800
        val reorderStats = measure(
            warmup = warmup,
            iterations = iters,
            setup = {
                rev += 1
                payload = makeBatchPayload(
                    batchId = "reorder-$rev",
                    baseRevision = rev - 1,
                    revision = rev,
                    operations = JSONArray().put(
                        JSONObject()
                            .put("op", "replaceChildren")
                            .put("parentId", "list-root")
                            .put("children", if (rev % 2 == 1) reversed else forward)
                    )
                )
            }
        ) {
            val res = doc.apply(payload)
            blackhole += res.revision
        }
        check(doc.revision == rev)
        printRow("apply(replaceChildren) $count rows reorder", reorderStats)
    }

    run {
        val baseCount = 1000
        val extraCount = 50
        val tree = makeListTree(baseCount)
        val doc = CraftNativeMutationDocument()
        doc.replace(tree)
        val baseIds = JSONArray()
        for (i in 0 until baseCount) baseIds.put("row-$i")
        var rev = 0
        var dropPayload = JSONObject()
        System.gc()
        val dropStats = measure(
            warmup = 150,
            iterations = 200,
            setup = {
                rev += 1
                val ops = JSONArray()
                val extendedIds = JSONArray()
                for (i in 0 until baseCount) extendedIds.put("row-$i")
                for (j in 0 until extraCount) {
                    val rowId = "extra-$rev-$j"
                    val labelId = "extra-$rev-$j-label"
                    ops.put(
                        JSONObject()
                            .put("op", "createNode")
                            .put("id", rowId)
                            .put("node", JSONObject().put("type", "View"))
                    )
                    ops.put(
                        JSONObject()
                            .put("op", "createNode")
                            .put("id", labelId)
                            .put("node", JSONObject().put("type", "Text").put("text", "Extra $j"))
                    )
                    ops.put(
                        JSONObject()
                            .put("op", "insertChild")
                            .put("parentId", rowId)
                            .put("childId", labelId)
                            .put("index", 0)
                    )
                    extendedIds.put(rowId)
                }
                ops.put(
                    JSONObject()
                        .put("op", "replaceChildren")
                        .put("parentId", "list-root")
                        .put("children", extendedIds)
                )
                doc.apply(makeBatchPayload("grow-$rev", rev - 1, rev, ops))

                rev += 1
                dropPayload = makeBatchPayload(
                    batchId = "drop-$rev",
                    baseRevision = rev - 1,
                    revision = rev,
                    operations = JSONArray().put(
                        JSONObject()
                            .put("op", "replaceChildren")
                            .put("parentId", "list-root")
                            .put("children", baseIds)
                    )
                )
            }
        ) {
            val res = doc.apply(dropPayload)
            blackhole += res.revision
        }
        check(doc.revision == rev)
        printRow("apply(replaceChildren) drop 50 of 1050", dropStats)
    }

    println()
    println("3. Targeted reads vs full tree materialization (1000 rows):")
    run {
        System.gc()
        val tree = makeListTree(1000, withWrapper = true)
        val doc = CraftNativeMutationDocument()
        doc.replace(tree)
        val targetId = "row-999-label"

        val leafStats = measure(warmup = 2000, iterations = 1000, batchSize = 50) {
            val n = doc.node(targetId)
            blackhole += n?.optJSONArray("children")?.length() ?: 0
        }
        val fullStats = measure(warmup = 30, iterations = 80) {
            val d = doc.document()
            blackhole += d?.optJSONArray("children")?.length() ?: 0
        }
        val matSpeedup = String.format(Locale.US, "%.0fx faster than full document", fullStats.p50Us / maxOf(leafStats.p50Us, 0.001))
        printRow("node(leaf) (1000 rows)", leafStats, note = matSpeedup)
        printRow("document() full materialize (1000 rows)", fullStats)

        val wrapperStats = measure(warmup = 2000, iterations = 1000, batchSize = 200) {
            if (doc.isSingleNonModalComponentWrapper("component-wrapper")) blackhole += 1
        }
        val parentMatStats = measure(warmup = 30, iterations = 80) {
            val n = doc.node("component-wrapper")
            blackhole += n?.optJSONArray("children")?.length() ?: 0
        }
        val wrapSpeedup = String.format(Locale.US, "%.0fx faster than node(parent)", parentMatStats.p50Us / maxOf(wrapperStats.p50Us, 0.0001))
        printRow("isSingleNonModalComponentWrapper(parent)", wrapperStats, note = wrapSpeedup)
    }

    if (blackhole == Long.MIN_VALUE) println(blackhole)
    println()
}
`

const workDir = mkdtempSync(join(tmpdir(), 'craft-android-bench-'))
try {
  writeFileSync(join(workDir, 'CraftNativeMutation.kt'), mutationSource)
  writeFileSync(join(workDir, 'BenchDriver.kt'), kotlinDriver)
  writeFileSync(join(workDir, 'settings.gradle'), "rootProject.name = 'craft-android-bench'\n")
  writeFileSync(join(workDir, 'gradle.properties'), 'org.gradle.jvmargs=-Xmx512m\n')
  writeFileSync(
    join(workDir, 'build.gradle'),
    `
repositories { mavenCentral() }
configurations {
    kotlinCompiler
    kotlinRuntime
}
dependencies {
    kotlinCompiler 'org.jetbrains.kotlin:kotlin-compiler-embeddable:${kotlinVersion}'
    kotlinRuntime 'org.jetbrains.kotlin:kotlin-stdlib:${kotlinVersion}'
    kotlinRuntime 'org.json:json:20240303'
}
tasks.register('compileBench', JavaExec) {
    classpath = configurations.kotlinCompiler
    mainClass = 'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler'
    args '-no-stdlib', '-no-reflect', '-classpath', configurations.kotlinRuntime.asPath,
         '-d', layout.buildDirectory.dir('classes').get().asFile.absolutePath,
         file('CraftNativeMutation.kt').absolutePath,
         file('BenchDriver.kt').absolutePath
}
tasks.register('runBench', JavaExec) {
    dependsOn 'compileBench'
    classpath = files(layout.buildDirectory.dir('classes')) + configurations.kotlinRuntime
    mainClass = 'dev.craft.bench.BenchDriverKt'
}
`,
  )

  console.log(`  Compiling CraftNativeMutation.kt (Kotlin ${kotlinVersion} + org.json:json:20240303)...\n`)

  const run = Bun.spawnSync({
    cmd: [gradle, '--no-daemon', '--console=plain', '--max-workers=2', '--quiet', 'runBench'],
    cwd: workDir,
    stdout: 'inherit',
    stderr: 'pipe',
  })
  if (run.exitCode !== 0) {
    console.error(new TextDecoder().decode(run.stderr))
    process.exit(run.exitCode)
  }
}
finally {
  rmSync(workDir, { recursive: true, force: true })
}
