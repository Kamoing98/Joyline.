# The main Jac application for the Codebase Genius system.
# This file defines the graph structure and the multi-agent orchestration.

# Import Python helpers for external operations (Git, OS, LLM simulation)
with entry {
    py_module (
        name="genius_tools", 
        mod_path="genius_helpers.py"
    );
}

# --- 1. GRAPH DEFINITIONS (Shared State) ---

node repo {
    has repo_url: str;
    has repo_name: str;
    has local_path: str;
    has readme_summary: str = "";
    has doc_path: str = "";
    has error_message: str = "";
}

node dir {
    has name: str;
    has path: str;
}

node file {
    has name: str;
    has path: str;
    has content: str;
    has is_analyzed: bool = false;
}

node ccg_entity {
    # Code Context Graph Entity: function, class, or module
    has name: str;
    has type: str; # Function, Class, Module
    has is_high_impact: bool = false; # For Supervisor prioritization
}

# Edge definitions for relationships
edge contains; # dir -(contains)-> file | dir
edge calls;    # ccg_entity -(calls)-> ccg_entity
edge inherits; # ccg_entity -(inherits)-> ccg_entity
edge composes; # ccg_entity -(composes)-> ccg_entity

# --- 2. AGENT DEFINITIONS (Walkers) ---

# --- 2.1 Repo Mapper Agent ---
walker repo_mapper {
    has target_url: str;

    can do_all_tasks {
        genius_tools.clone_repo();
        genius_tools.generate_file_tree();
        genius_tools.summarize_readme_llm();
        genius_tools.cleanup();
    }
}

    @construct {
        # 1. Accept a GitHub URL and clone it.
        try {
            # Use `root` as the starting point (must be a `repo` node)
            local_path = self.clone_repo(target_url);
            
            # Update the root node with path and name
            root.local_path = local_path;
            
            # Extract repository name from URL for documentation
            repo_name = local_path.split("/")[-1];
            root.repo_name = repo_name;
            
            # 2. Repository mapping: Generate file tree data
            file_data = self.generate_file_tree(local_path);

            # 3. Build the graph structure
            files = {}; # Map of path to file node
            
            # Create a simple mapping structure {dirname: dirnode}
            dirs = {}; 
            
            for f in file_data:
                # Find or create the directory node
                if f['dir'] not in dirs:
                    d_node = dir(name=f['dir'].split('/')[-1], path=f['dir']);
                    dirs[f['dir']] = d_node;
                    
                    # Connect to root or parent directory
                    if f['dir'] == '.':
                        root +[contains]+> d_node;
                    else:
                        parent_path = "/".join(f['dir'].split('/')[:-1])
                        if parent_path not in dirs:
                            # Handle case where parent wasn't created first (e.g. root)
                            root +[contains]+> d_node;
                        else:
                            dirs[parent_path] +[contains]+> d_node;

                # Create the file node and connect it
                f_node = file(name=f['name'], path=f['path'], content=f['content']);
                dirs[f['dir']] +[contains]+> f_node;
                files[f['path']] = f_node;

                # 4. Implement readme summariser
                if f['name'] == 'README.md' or f['name'] == 'readme.txt':
                    if not f['content'].startswith("[File too large"):
                        summary = self.summarize_readme_llm(f['content']);
                        root.readme_summary = summary;

            # Cleanup (Crucial: to avoid running out of space in the environment)
            # This is typically done by the Supervisor at the very end, but for safety:
            # self.cleanup(local_path); 

            std.out(f"RepoMapper: Successfully mapped {len(file_data)} files. Summary: {root.readme_summary[:50]}...");
        } catch e {
            root.error_message = e.message;
            std.err(f"RepoMapper Error: {e.message}");
        }
    }
}

# --- 2.2 Code Analyzer Agent ---
walker code_analyzer {
    # Performs deeper analysis: parsing and CCG construction.

    has ccg_summary: str = "";

    can genius_tools.parse_and_build_ccg;

    @construct {
        # High-level planning by the Supervisor determined initial targets
        # Walk only the files that need analysis.
        visit --> node::file by e.is_analyzed == false with * {
            if (e.name.endswith(('.py', '.jac')) and not e.content.startswith("[File too large")) {
                
                # 1. Parse source files
                ccg_entities = self.parse_and_build_ccg(e.path, e.content);
                
                # 2. Construct Code Context Graph (CCG)
                for entity in ccg_entities:
                    new_ccg_node = ccg_entity(name=entity['name'], type=entity['type']);
                    e +[contains]+> new_ccg_node;
                    
                    # Simulate building edges
                    for rel_type, targets in entity['relationships'].items():
                        for target_name in targets:
                            # In a real system, we'd query for the target node.
                            # Here, we simulate linking to a placeholder node for clarity.
                            placeholder_node = ccg_entity(name=target_name, type="Placeholder");
                            e +[contains]+> placeholder_node;
                            
                            if rel_type == 'calls':
                                new_ccg_node +[calls]+> placeholder_node;
                            elif rel_type == 'inherits':
                                new_ccg_node +[inherits]+> placeholder_node;
                            elif rel_type == 'composes':
                                new_ccg_node +[composes]+> placeholder_node;
                                
                    self.ccg_summary += f"- Found {entity['type']} `{entity['name']}` in `{e.path}`. Relationships: {entity['relationships']}\n";
                
                e.is_analyzed = true; # Mark as complete
                std.out(f"CodeAnalyzer: Analyzed {e.path}");
            } else {
                 e.is_analyzed = true; # Mark non-code files as analyzed to skip
            }
        }
    }
}


# --- 2.3 DocGenie Agent ---
walker doc_genie {
    # Synthesises the final documentation.

    can genius_tools.generate_markdown_doc;
    
    @construct {
        
        # 1. Collect all data from the graph
        repo_node = visitor.h.root;
        
        if (repo_node.error_message) {
             std.err("DocGenie: Cannot proceed due to prior errors.");
             repo_node.doc_path = "Error";
             return;
        }

        # Collect file tree data for the Markdown generation helper
        file_tree_data = [];
        ccg_summary = "";
        
        visit repo_node;
        
        # Traverse the entire graph to collect information
        visit --> node::file with * {
            file_tree_data.append({
                'path': e.path,
                'dir': "/".join(e.path.split('/')[:-1]) or '.',
                'name': e.name,
                'content': e.content # Content is primarily used for the CCG/Readme
            });
            
            # Collect CCG summary (simplified: we rely on the CodeAnalyzer's summary 
            # or traverse CCG nodes directly for better detail)
            visit e +[contains]+> node::ccg_entity with * {
                ccg_summary += f"* {e.name} ({e.type}) in {e.path} is related to other entities.\n";
            }
        }
        
        # 2. Synthesize the final documentation
        final_doc_content = self.generate_markdown_doc(
            repo_node.repo_name,
            file_tree_data,
            ccg_summary,
            repo_node.readme_summary
        );
        
        # 3. Save the documentation locally
        doc_dir = "./outputs/" + repo_node.repo_name;
        doc_filename = "docs.md";
        doc_path = doc_dir + "/" + doc_filename;

        # Create output directory if it doesn't exist (simulated via file write)
        std.fs.make_dir(doc_dir);
        std.fs.write_file(doc_path, final_doc_content);
        
        repo_node.doc_path = doc_path;
        std.out(f"DocGenie: Documentation saved to {doc_path}");
    }
}


# --- 2.4 Code Genius Agent (Supervisor) ---
walker code_genius {
    # Orchestrates the entire workflow.
    
    has repo_url: str;
    
    can genius_tools.cleanup;

    @construct {
        std.out(f"Supervisor: Starting analysis for {repo_url}");
        
        # 1. Initialize the Graph Root and Shared State
        r_node = repo(repo_url=repo_url);
        
        # 2. Repository mapping (Delegation to RepoMapper)
        r_node: repo_mapper(target_url=repo_url);
        
        if (r_node.error_message) {
            std.err(f"Supervisor: Workflow failed during mapping: {r_node.error_message}");
            return;
        }

        # 3. High-level planning (Prioritization)
        # Find all code files and prioritize based on name (e.g., main.py, app.py)
        # In a real implementation, this would use the readme_summary for smarter planning.
        visit r_node --> node::file by e.name.endswith(('.py', '.jac')) with * {
            if (e.name == 'main.py' or e.name == 'app.py' or e.name == 'init.jac') {
                e.is_analyzed = false; # Explicitly set to false for analysis
                # Optionally, mark as high-impact for deeper analysis
                visit e +[contains]+> node::ccg_entity with * {
                    e.is_high_impact = true;
                }
            }
        }

        # 4. Iterative analysis (Delegation to CodeAnalyzer)
        # The analyzer will visit only files with is_analyzed == false
        r_node: code_analyzer();

        # 5. Documentation generation (Delegation to DocGenie)
        r_node: doc_genie();

        # 6. Final cleanup of cloned repository
        if (r_node.local_path) {
            self.cleanup(r_node.local_path);
        }
        
        std.out(f"Supervisor: Workflow complete. Documentation available at {r_node.doc_path}");
    }
}

# --- 3. API EXPOSURE (Jac Server) ---

# Exposes an HTTP interface to trigger the workflow and download the result.
with entry {
    # Set up the server on a default port (e.g., 8080)
    jac_server(
        root_walker=code_genius,
        walker_args=[
            # This walker takes one argument: repo_url
            # The client must provide a query parameter 'repo_url'
        ],
        host="0.0.0.0",
        port=8080
    );
}

# Example Usage: 
# Once the server is running, a user can access the API via:
# http://localhost:8080/code_genius?repo_url=https://github.com/vslaykovsky/jac-http-server
# The walker will execute and save the documentation to ./outputs/<repo_name>/docs.md.
