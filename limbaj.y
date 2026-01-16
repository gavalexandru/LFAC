%code requires {
    #include <vector>
    #include "AST.h"
}

%{
#include <iostream>
#include <string>
#include <vector>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include "SymbolTable.h"
#include "AST.h"

using namespace std;

extern FILE* yyin;
extern char* yytext;
extern int yylineno;
extern int yylex();

void yyerror(const char * s);

map<string, SymbolTable*> SymbolTable::classTableMap;

SymbolTable* globalTable = new SymbolTable("global");
SymbolTable* currentTable = globalTable;

string pendingFuncSignature; 
string currentFuncName;
string currentFuncType;
vector<pair<string, string>> tempParams;

int errorCount = 0;

string s(char* str) { return str ? string(str) : ""; }

%}

%union {
     char* str_val;             
     int num;
     bool boolval;
     float floatval;
     
     ASTNode* node;
     std::vector<ASTNode*>* node_list; 
}

%token BGIN END 

%token<str_val> ID TYPE CLASS ASSIGN RETURN PRINT IF ELSE FOR WHILE OR NOT AND NOT_EQUAL EQUAL LESS GREATER LESS_EQUAL GREATER_EQUAL NEW
%token<num> INTEGER
%token<boolval> TRUE FALSE
%token<floatval> FLOAT


%type <node> expr expr_bool function_call statements block_decl main_decl block_declarations build_block function_body function_body_decl function_return variables
%type <node_list> function_call_parameters

%left ELSE 
%left OR
%left AND
%nonassoc EQUAL NOT_EQUAL LESS LESS_EQUAL GREATER GREATER_EQUAL
%left '+' '-'
%left '*' '/' '%'
%right NOT

%start progr

%%
progr : global main {
    if (errorCount == 0) {
            cout << "The program is correct!" << endl;
            ofstream fout("tables.txt");
            globalTable->printTable(fout);
            fout.close();
        } 
        else {
            cout << "Program failed with " << errorCount << " errors." << endl;
        }
}
      ;

global : global_decl                
       | global global_decl   
       ;
       
main : BGIN main_declarations RETURN expr ';' END
     | BGIN main_declarations RETURN expr_bool ';' END
     | BGIN main_declarations END
     ;

global_decl : variables
            | build_class 
            | build_function
            | statements 
            ;
            
variables : TYPE ID ';' {
        if (currentTable->lookupCurrentScope($2)) {
            string msg = "Variable '" + s($2) + "' already declared in this scope.";
            yyerror(msg.c_str());
            errorCount++;
            $$ = nullptr;
        } 
        else {
            currentTable->addVar($2, $1);
            $$ = new ASTNode(NODE_VAR_DECL, $2, $1);
        }
        }
          | ID ID ';' {
            if(currentTable->classExists($1)) {
                 if (currentTable->lookupCurrentScope($2)) {
                    string msg = "Variable '" + s($2) + "' already declared.";
                    yyerror(msg.c_str());
                    errorCount++;
                    $$ = nullptr;
                 } 
                 else {
                    currentTable->addVar($2, $1);
                    $$ = new ASTNode(NODE_VAR_DECL, $2, $1);
                 }
            } 
            else {
                string msg = "Type '" + s($1) + "' is undefined (not a valid class).";
                yyerror(msg.c_str());
                errorCount++;
                $$ = nullptr;
            }
        }
          | ID ID ASSIGN NEW ID '(' ')'    ';' {
            if(!currentTable->classExists($1)) {
                string msg = "Type '" + s($1) + "' is undefined.";
                yyerror(msg.c_str());
                errorCount++;
                $$ = nullptr;
            } 
            else if (strcmp($1, $5) != 0) {
                yyerror("Type mismatch in object instantiation.");
                errorCount++;
                $$ = nullptr;
            } 
            else {
                 if (currentTable->lookupCurrentScope($2)) {
                    string msg = "Variable '" + s($2) + "' already declared.";
                    yyerror(msg.c_str());
                    errorCount++;
                    $$ = nullptr;
                 } 
                 else {
                    currentTable->addVar($2, $1);
                    $$ = new ASTNode(NODE_VAR_DECL, $2, $1);
                 }
            }
        }
          ;

class_header : CLASS ID {
        if (currentTable->classExists($2)) {
             string msg = "Class '" + s($2) + "' is already defined.";
             yyerror(msg.c_str());
             errorCount++;
             currentTable = new SymbolTable($2, currentTable);
        } 
        else {
             SymbolTable* classScope = new SymbolTable($2, currentTable);
             currentTable->addClass($2, classScope);
             currentTable = classScope;
        }
    };

build_class : class_header '{' class_content '}' { 
        currentTable = currentTable->parent; 
    };

class_content : class_body
              | /* empty */
              ;

class_body : class_body_decl
           | class_body class_body_decl
           ;

           
class_body_decl : variables
                | build_function 
                | ID ASSIGN expr ';' {
                    SymbolInfo* info = currentTable->lookup($1);
                    if(!info) { 
                        yyerror("Variable undefined."); errorCount++; 
                    }
                    else if(info->type != $3->exprType) { 
                        yyerror("Type mismatch in assignment."); errorCount++; 
                    }
                }
                | ID ASSIGN expr_bool ';'
                | ID ASSIGN '"' ID '"' ';'
                ;    

build_function : function_header '{' function_body function_return '}' {
                    SymbolInfo* funcSym = currentTable->parent->lookup(pendingFuncSignature);
                    if (funcSym) {
                        ASTNode* completeBody = new ASTNode(NODE_BLOCK, "func_block", "void");
                        if ($3) completeBody->children.push_back($3);
                        if ($4) completeBody->children.push_back($4);
                        funcSym->astBody = completeBody;
                    }
                    currentTable = currentTable->parent;
              }
               | function_header ';' {
                    currentTable = currentTable->parent;
              }
               ;
               
function_header : function_base '(' function_parameters ')' {
                if (!currentTable->addFunc(currentFuncType, currentFuncName, tempParams)) {
                    string msg = "Function '" + currentFuncName + "' redefined with same signature.";
                    yyerror(msg.c_str());
                    errorCount++;
                }

                pendingFuncSignature = currentTable->buildsignature(currentFuncName, tempParams);
                currentTable = new SymbolTable(pendingFuncSignature, currentTable);

                for(auto const& p : tempParams) {
                    if(!currentTable->addVar(p.second, p.first)) {
                        yyerror("Duplicate parameter name.");
                        errorCount++;
                    }
                }
                tempParams.clear();
            }
                | function_base '(' ')' {
                if (!currentTable->addFunc(currentFuncType, currentFuncName, {})) {
                    string msg = "Function '" + currentFuncName + "' redefined.";
                    yyerror(msg.c_str());
                    errorCount++;
                }
                pendingFuncSignature = currentFuncName + "()";
                currentTable = new SymbolTable(pendingFuncSignature, currentTable);
            }
                ;
                
function_base : TYPE ID {
                currentFuncType = $1;
                currentFuncName = $2;
            }    
              ;

function_parameters : TYPE ID { 
                        tempParams.push_back({$1, $2}); 
                    }
                    | TYPE ID ',' function_parameters { 
                        tempParams.insert(tempParams.begin(), {$1, $2}); 
                    }
                    | ID ID { 
                        if(!currentTable->classExists($1)) { yyerror("Unknown type in function param."); errorCount++; }
                        tempParams.push_back({$1, $2}); 
                    }
                    | ID ID ',' function_parameters { 
                        if(!currentTable->classExists($1)) { yyerror("Unknown type in function param."); errorCount++; }
                        tempParams.insert(tempParams.begin(), {$1, $2}); 
                    }
                    ;

function_body : function_body_decl {
                    ASTNode* block = new ASTNode(NODE_BLOCK, "body", "void");
                    if($1) block->children.push_back($1);
                    $$ = block;
              }
              | function_body function_body_decl {
                    $$ = $1;
                    if($2) $$->children.push_back($2);
              }
              ;
              
function_body_decl : variables { $$ = $1; } 
              | statements { $$ = $1; }          
              ;

function_return : RETURN expr ';' {
                    $$ = new ASTNode(NODE_RETURN, "return", $2->exprType, $2);
                }
                | RETURN expr_bool ';' {
                    $$ = new ASTNode(NODE_RETURN, "return", "bool", $2);
                }
                ;

function_call_parameters : expr {
                            $$ = new vector<ASTNode*>();
                            $$->push_back($1);
                         }
                         | expr ',' function_call_parameters {
                            $3->insert($3->begin(), $1);
                            $$ = $3;
                         }
                         | expr_bool {
                            $$ = new vector<ASTNode*>();
                            $$->push_back($1);
                         }
                         | expr_bool ',' function_call_parameters {
                             $3->insert($3->begin(), $1);
                             $$ = $3;
                         }
                         ;

                
statements: ID ASSIGN expr ';' {
            SymbolInfo* info = currentTable->lookup($1);
            if (info == nullptr) {
                string msg = "Cannot assign to undefined variable '" + string($1) + "'.";
                yyerror(msg.c_str());
                errorCount++;
                $$ = nullptr;
            } 
            else {
                if (info->type != $3->exprType) {
                    string msg = "Type mismatch assignment. Variable '" + s($1) + "' is " + info->type + " but assigned " + $3->exprType;
                    yyerror(msg.c_str());
                    errorCount++;
                    $$ = nullptr;
                } 
                else {
                    ASTNode* idNode = new ASTNode($1, info->type);
                    $$ = new ASTNode(NODE_ASSIGN, "assign", info->type, idNode, $3);
                }
            }
        }
         | ID ASSIGN expr_bool ';' {
            SymbolInfo* info = currentTable->lookup($1);
            if (!info) { 
                yyerror("Undefined variable."); errorCount++; $$ = nullptr; 
            }
            else if (info->type != "bool") { 
                yyerror("Cannot assign bool to non-bool variable."); errorCount++; $$ = nullptr; 
            }
            else {
                 ASTNode* idNode = new ASTNode($1, info->type);
                 $$ = new ASTNode(NODE_ASSIGN, "assign", "bool", idNode, $3);
            }
         }
         | ID ASSIGN '"' ID '"' ';' {
             SymbolInfo* info = currentTable->lookup($1);
             if (!info) { 
                 yyerror("Undefined variable."); errorCount++; $$ = nullptr; 
             }
             else if (info->type != "string") { 
                 yyerror("Cannot assign string to non-string variable."); errorCount++; $$ = nullptr; 
             }
             else {
                 ASTNode* idNode = new ASTNode($1, "string");
                 ASTNode* strVal = new ASTNode(Value(string($4)));
                 $$ = new ASTNode(NODE_ASSIGN, "assign", "string", idNode, strVal);
             }
         }
         | ID '.' ID ASSIGN expr_bool ';' {
             SymbolInfo* obj = currentTable->lookup($1);
             if(!obj) { 
                 yyerror("Object undefined."); errorCount++; 
                 $$ = nullptr;
             }
             else if(!SymbolTable::classTableMap.count(obj->type)) { 
                 yyerror("Variable is not a class instance."); errorCount++; 
                 $$ = nullptr;
             }
             else {
                 SymbolTable* classScope = SymbolTable::classTableMap[obj->type];
                 SymbolInfo* field = classScope->lookupCurrentScope($3);
                 if(!field) { 
                     string msg = "Class " + obj->type + " has no field " + s($3); yyerror(msg.c_str()); errorCount++; 
                     $$ = nullptr;
                 }
                 else if(field->type != "bool") { 
                     yyerror("Field is not bool."); errorCount++; 
                     $$ = nullptr;
                 }
                 else {
                     string memberName = string($1) + "." + string($3);
                     currentTable->addVar(memberName, "bool"); 
                     ASTNode* idNode = new ASTNode(memberName, "bool");
                     $$ = new ASTNode(NODE_ASSIGN, "assign", "bool", idNode, $5);
                 }
             }
         }
         | ID '.' ID ASSIGN expr ';' {
             SymbolInfo* obj = currentTable->lookup($1);
             if(!obj) { 
                 yyerror("Object undefined."); errorCount++; 
                 $$ = nullptr;
             } 
             else {
                 if(!SymbolTable::classTableMap.count(obj->type)) {
                     string msg = "'" + s($1) + "' is not an object.";
                     yyerror(msg.c_str()); errorCount++;
                     $$ = nullptr;
                 } 
                 else {
                     SymbolTable* classScope = SymbolTable::classTableMap[obj->type];
                     SymbolInfo* field = classScope->lookupCurrentScope($3);
                     if(!field) {
                         string msg = "Field '" + s($3) + "' not found in class '" + obj->type + "'.";
                         yyerror(msg.c_str()); errorCount++;
                         $$ = nullptr;
                     } 
                     else {
                         if(field->type != $5->exprType) {
                             yyerror("Type mismatch in field assignment."); errorCount++;
                             $$ = nullptr;
                         } else {
                             string memberName = string($1) + "." + string($3);
                             currentTable->addVar(memberName, field->type);
                             ASTNode* idNode = new ASTNode(memberName, field->type);
                             $$ = new ASTNode(NODE_ASSIGN, "assign", field->type, idNode, $5);
                         }
                     }
                 }
             }
         }
         | build_block { $$ = $1; }
         | PRINT '(' function_call_parameters ')' ';' {
            if ($3->size() > 1) {
                yyerror("Print function accepts only one argument.");
                errorCount++;
                $$ = nullptr;
            } 
            else {
                ASTNode* exprNode = $3->at(0);
                $$ = new ASTNode(NODE_PRINT, "print", "void", exprNode, nullptr);
            }
            delete $3; 
        }
         | function_call ';' {
             $$ = $1;
         }
         ;
         
build_block : IF '(' expr_bool ')' '{' block_declarations '}' { 
                ASTNode* ifNode = new ASTNode(NODE_IF, "if", "void");
                ifNode->children.push_back($3); 
                ifNode->children.push_back($6); 
                $$ = ifNode;
            }
            | WHILE '(' expr_bool ')' '{' block_declarations '}' { 
                ASTNode* whileNode = new ASTNode(NODE_WHILE, "while", "void");
                whileNode->children.push_back($3); 
                whileNode->children.push_back($6); 
                $$ = whileNode;
            }
            | FOR '(' ID ASSIGN expr ';' expr_bool ';' ID ASSIGN expr ')' '{' block_declarations '}' { 
                SymbolInfo* initInfo = currentTable->lookup($3);
                ASTNode* initNode = nullptr;
                if (!initInfo) {
                    yyerror("Undefined variable in for-loop initialization.");
                    errorCount++;
                } else {
                    ASTNode* idNode = new ASTNode($3, initInfo->type);
                    initNode = new ASTNode(NODE_ASSIGN, "assign", initInfo->type, idNode, $5);
                }
                SymbolInfo* stepInfo = currentTable->lookup($9);
                ASTNode* stepNode = nullptr;
                if (!stepInfo) {
                    yyerror("Undefined variable in for-loop step.");
                    errorCount++;
                } else {
                    ASTNode* idNode = new ASTNode($9, stepInfo->type);
                    stepNode = new ASTNode(NODE_ASSIGN, "assign", stepInfo->type, idNode, $11);
                }
                ASTNode* whileBody = new ASTNode(NODE_BLOCK, "while_body", "void");
                if ($14) whileBody->children.push_back($14);
                if (stepNode) whileBody->children.push_back(stepNode);
                ASTNode* whileNode = new ASTNode(NODE_WHILE, "while", "void");
                whileNode->children.push_back($7);
                whileNode->children.push_back(whileBody);
                ASTNode* forBlock = new ASTNode(NODE_BLOCK, "for_block", "void");
                if (initNode) forBlock->children.push_back(initNode);
                forBlock->children.push_back(whileNode);
                $$ = forBlock;
            }
            | IF '(' expr_bool ')' '{' block_declarations '}' ELSE '{' block_declarations '}' { 
                ASTNode* ifNode = new ASTNode(NODE_IF, "if_else", "void");
                ifNode->children.push_back($3); 
                ifNode->children.push_back($6); 
                ifNode->children.push_back($10); 
                $$ = ifNode;
            }
            ;
                
block_declarations : block_decl { 
                      ASTNode* block = new ASTNode(NODE_BLOCK, "block", "void");
                      if($1) block->children.push_back($1);
                      $$ = block;
                  }
                  | block_declarations block_decl { 
                      $$ = $1;
                      if($2) $$->children.push_back($2);
                  }
                  ;

block_decl : statements { $$ = $1; }
          | RETURN expr ';' { $$ = nullptr; }
          | RETURN expr_bool ';' { $$ = nullptr; }
          ;

function_call : ID '(' function_call_parameters ')' {
                vector<string> argTypes;
                for(auto node : *$3) {
                    argTypes.push_back(node->exprType);
                }

                string sig = currentTable->buildCallSignature($1, argTypes);
                SymbolInfo* func = currentTable->lookup(sig);
                
                if (!func) {
                    string msg = "Function '" + sig + "' not defined.";
                    yyerror(msg.c_str());
                    errorCount++;
                    $$ = new ASTNode(NODE_OTHER, "OTHER", "error");
                } 
                else {
                    ASTNode* callNode = new ASTNode(NODE_CALL, sig, func->returnType);
                    callNode->children = *$3; 
                    $$ = callNode;
                }
                delete $3; 
              }
              | ID '(' ')' {
                  string sig = string($1) + "()";
                  SymbolInfo* func = currentTable->lookup(sig);
                  if(!func) { 
                      yyerror("Function undefined."); 
                      errorCount++; 
                      $$ = new ASTNode(NODE_OTHER, "OTHER", "error"); 
                  } 
                  else { 
                      ASTNode* callNode = new ASTNode(NODE_CALL, sig, func->returnType);
                      $$ = callNode;
                  }
              }
              ;

expr : expr '+' expr {
           if ($1->exprType != $3->exprType) {
               yyerror("Type mismatch in addition.");
               errorCount++;
               $$ = new ASTNode(Value()); 
           } 
           else {
               $$ = new ASTNode(NODE_OP, "+", $1->exprType, $1, $3);
           }
       }
     | expr '-' expr {
           if ($1->exprType != $3->exprType) { 
               yyerror("Type mismatch -"); errorCount++; $$ = new ASTNode(Value()); 
           }
           else {
               $$ = new ASTNode(NODE_OP, "-", $1->exprType, $1, $3);
           }
       }
     | expr '*' expr {
           if ($1->exprType != $3->exprType) { 
               yyerror("Type mismatch *"); errorCount++; $$ = new ASTNode(Value()); 
           }
           else {
               $$ = new ASTNode(NODE_OP, "*", $1->exprType, $1, $3);
           }
       }
     | expr '%' expr {
           if ($1->exprType != "int" || $3->exprType != "int") { 
               yyerror("Modulo requires int."); errorCount++; $$ = new ASTNode(Value()); 
           }
           else {
               $$ = new ASTNode(NODE_OP, "%", "int", $1, $3);
           }
       }
     | expr '/' expr {
           if ($1->exprType != $3->exprType) { 
               yyerror("Type mismatch /"); errorCount++; $$ = new ASTNode(Value()); 
           }
           else {
               $$ = new ASTNode(NODE_OP, "/", $1->exprType, $1, $3);
           }
       }
     | ID {
           SymbolInfo* info = currentTable->lookup($1);
           if (info == nullptr) {
               string msg = "Identifier '" + string($1) + "' is not defined.";
               yyerror(msg.c_str());
               errorCount++;
               $$ = new ASTNode(Value()); 
           } 
           else {
               $$ = new ASTNode($1, info->type);
           }
      }
     | INTEGER { $$ = new ASTNode(Value($1)); }
     | FLOAT   { $$ = new ASTNode(Value($1)); }
     | '(' expr')' { $$ = $2; }
     | ID '.' ID {
          SymbolInfo* obj = currentTable->lookup($1);
          if(!obj) {
              yyerror("Undefined variable."); errorCount++; $$ = new ASTNode(Value());
          } 
          else {
              if(!SymbolTable::classTableMap.count(obj->type)) {
                  yyerror("Not an object."); errorCount++; $$ = new ASTNode(Value());
              } 
              else {
                  SymbolTable* classScope = SymbolTable::classTableMap[obj->type];
                  SymbolInfo* field = classScope->lookupCurrentScope($3);
                  if(!field) {
                      yyerror("Field not found."); errorCount++; $$ = new ASTNode(Value());
                  } 
                  else {
                      string memberName = string($1) + "." + string($3);
                      $$ = new ASTNode(memberName, field->type);
                  }
              }
          }
     } 
     | ID '.' ID '(' function_call_parameters ')' {
          SymbolInfo* obj = currentTable->lookup($1);
          if(!obj || !SymbolTable::classTableMap.count(obj->type)) {
               yyerror("Invalid object method call."); errorCount++; $$ = new ASTNode(Value());
          } 
          else {
               SymbolTable* classScope = SymbolTable::classTableMap[obj->type];
               
               vector<string> argTypes;
               for(auto node : *$5) argTypes.push_back(node->exprType);
               
               string sig = classScope->buildCallSignature($3, argTypes); 
               SymbolInfo* func = classScope->lookupCurrentScope(sig);
               if(!func) {
                   string msg = "Method " + sig + " not found in class " + obj->type;
                   yyerror(msg.c_str()); errorCount++; $$ = new ASTNode(Value());
               } 
               else {
                   string methodLabel = obj->type + "::" + sig;
                   ASTNode* callNode = new ASTNode(NODE_CALL, methodLabel, func->returnType);
                   callNode->children = *$5;
                   $$ = callNode;
               }
          }
          delete $5;
     }
     | function_call { $$ = $1; }
     ;

expr_bool : expr LESS expr {
                if($1->exprType != $3->exprType) { yyerror("Comparison type mismatch."); errorCount++; }
                $$ = new ASTNode(NODE_OP, "<", "bool", $1, $3);
            }
          | expr GREATER expr {
                if($1->exprType != $3->exprType) { yyerror("Comparison type mismatch."); errorCount++; }
                $$ = new ASTNode(NODE_OP, ">", "bool", $1, $3);
          }
          | expr EQUAL expr {
                if($1->exprType != $3->exprType) { yyerror("Comparison type mismatch."); errorCount++; }
                $$ = new ASTNode(NODE_OP, "==", "bool", $1, $3);
          }
          | expr NOT_EQUAL expr {
                if($1->exprType != $3->exprType) { yyerror("Comparison type mismatch."); errorCount++; }
                $$ = new ASTNode(NODE_OP, "!=", "bool", $1, $3);
          }
          | expr LESS_EQUAL expr {
                if($1->exprType != $3->exprType) { yyerror("Comparison type mismatch."); errorCount++; }
                $$ = new ASTNode(NODE_OP, "<=", "bool", $1, $3);
          }
          | expr GREATER_EQUAL expr {
                if($1->exprType != $3->exprType) { yyerror("Comparison type mismatch."); errorCount++; }
                $$ = new ASTNode(NODE_OP, ">=", "bool", $1, $3);
          }
          | TRUE EQUAL expr     { $$ = new ASTNode(NODE_OP, "==", "bool", new ASTNode(Value(true)), $3); }
          | TRUE NOT_EQUAL expr { $$ = new ASTNode(NODE_OP, "!=", "bool", new ASTNode(Value(true)), $3); }
          | FALSE EQUAL expr    { $$ = new ASTNode(NODE_OP, "==", "bool", new ASTNode(Value(false)), $3); }
          | FALSE NOT_EQUAL expr{ $$ = new ASTNode(NODE_OP, "!=", "bool", new ASTNode(Value(false)), $3); }
          | expr NOT_EQUAL TRUE { $$ = new ASTNode(NODE_OP, "!=", "bool", $1, new ASTNode(Value(true))); }
          | expr EQUAL TRUE     { $$ = new ASTNode(NODE_OP, "==", "bool", $1, new ASTNode(Value(true))); }
          | expr NOT_EQUAL FALSE{ $$ = new ASTNode(NODE_OP, "!=", "bool", $1, new ASTNode(Value(false))); }
          | expr EQUAL FALSE    { $$ = new ASTNode(NODE_OP, "==", "bool", $1, new ASTNode(Value(false))); }
          
          | expr_bool AND expr_bool { $$ = new ASTNode(NODE_OP, "&&", "bool", $1, $3); }
          | expr_bool OR expr_bool  { $$ = new ASTNode(NODE_OP, "||", "bool", $1, $3); }
          | NOT expr_bool           { $$ = new ASTNode(NODE_OP, "!", "bool", $2, nullptr); }
          | '(' expr_bool ')'       { $$ = $2; }
          | TRUE                    { $$ = new ASTNode(Value(true)); }
          | FALSE                   { $$ = new ASTNode(Value(false)); }
          ;        

main_declarations : main_decl
                  | main_declarations main_decl
                  ;

          
main_decl : statements {
                
                if ($1 != nullptr && errorCount == 0) {
                    $1->evaluate(currentTable);
                }
          }
          ;


%%
void yyerror(const char * s){
     cout << "Error: " << s << " at line: " << yylineno << endl;
}

int main(int argc, char** argv){
     if(argc > 1) yyin=fopen(argv[1],"r");
     yyparse();
}
