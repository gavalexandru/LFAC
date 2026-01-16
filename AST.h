#ifndef AST_H
#define AST_H

#include <iostream>
#include <string>
#include <vector>
#include <cmath>
#include "SymbolTable.h"

using namespace std;

struct Value {
    string type; 
    int iVal = 0;
    float fVal = 0.0;
    bool bVal = false;
    string sVal = "";
    bool isReturn = false; 

    Value() : type("error") {} 
    Value(int v) : type("int"), iVal(v) {}
    Value(float v) : type("float"), fVal(v) {}
    Value(bool v) : type("bool"), bVal(v) {}
    Value(string v) : type("string"), sVal(v) {}

    void print() {
        if (type == "int") cout << iVal;
        else if (type == "float") cout << fVal;
        else if (type == "bool") cout << (bVal ? "true" : "false");
        else if (type == "string") cout << sVal;
        else cout << "void/undefined"; 
    }
};

enum NodeType { 
    NODE_ID, NODE_CONST, NODE_OP, NODE_ASSIGN, NODE_PRINT, NODE_OTHER,
    NODE_BLOCK, NODE_IF, NODE_WHILE, NODE_CALL, NODE_RETURN, NODE_VAR_DECL
};

class ASTNode {
public:
    NodeType nodeType;
    string label;      
    string exprType;   
    ASTNode *left, *right;
    vector<ASTNode*> children; 
    Value constVal;    

    ASTNode(Value v) : nodeType(NODE_CONST), label(v.type), exprType(v.type), left(nullptr), right(nullptr), constVal(v) {}

    ASTNode(string idName, string type) : nodeType(NODE_ID), label(idName), exprType(type), left(nullptr), right(nullptr) {}

    ASTNode(NodeType t, string lbl, string eType, ASTNode* l = nullptr, ASTNode* r = nullptr) 
        : nodeType(t), label(lbl), exprType(eType), left(l), right(r) {}

    Value evaluate(SymbolTable* table) {
        if (!this) return Value();

        if (nodeType == NODE_VAR_DECL) {
            table->addVar(label, exprType);
            return Value();
        }

        if (nodeType == NODE_BLOCK) {
            Value ret;
            for (auto child : children) {
                if(child) { 
                    ret = child->evaluate(table);
                    if (ret.isReturn) return ret; 
                }
            }
            return Value(); 
        }

        if (nodeType == NODE_RETURN) {
            Value res = left->evaluate(table);
            res.isReturn = true;
            return res;
        }

        if (nodeType == NODE_CALL) {
            SymbolInfo* funcInfo = nullptr;
            SymbolTable* parentScope = nullptr;

            size_t colonPos = label.find("::");
            if (colonPos != string::npos) {
                string className = label.substr(0, colonPos);
                string funcSig = label.substr(colonPos + 2);

                if (SymbolTable::classTableMap.count(className)) {
                    SymbolTable* classScope = SymbolTable::classTableMap[className];
                    funcInfo = classScope->lookup(funcSig);
                    parentScope = classScope; 
                }
            } else {
                funcInfo = table->lookup(label);
                parentScope = table;
                while(parentScope->parent != nullptr && parentScope->scopeName != "global") {
                    parentScope = parentScope->parent;
                }
            }
            
            if (!funcInfo || !funcInfo->astBody) {
                if (exprType == "int") return Value(0);
                if (exprType == "float") return Value(0.0f);
                if (exprType == "bool") return Value(false);
                if (exprType == "string") return Value("");
                return Value();
            }

            ASTNode* funcBody = (ASTNode*)funcInfo->astBody;

            vector<Value> argValues;
            for(auto argNode : children) {
                argValues.push_back(argNode->evaluate(table));
            }

            SymbolTable* funcScope = new SymbolTable("exec_" + label, parentScope);

            for(size_t i=0; i < funcInfo->params.size(); ++i) {
                string pType = funcInfo->params[i].first;
                string pName = funcInfo->params[i].second;
                
                funcScope->addVar(pName, pType);
                SymbolInfo* varParam = funcScope->lookup(pName);
                
                if (varParam) {
                    Value v = argValues[i];
                    if (v.type == "int") varParam->value = to_string(v.iVal);
                    else if (v.type == "float") varParam->value = to_string(v.fVal);
                    else if (v.type == "bool") varParam->value = v.bVal ? "true" : "false";
                    else if (v.type == "string") varParam->value = v.sVal;
                }
            }

            Value result = funcBody->evaluate(funcScope);
            
            result.isReturn = false; 
            return result;
        }

        if (nodeType == NODE_IF) {
            Value cond = children[0]->evaluate(table);
            if (cond.bVal) {
                if(children.size() > 1 && children[1]) {
                    Value ret = children[1]->evaluate(table);
                    if(ret.isReturn) return ret;
                }
            } else {
                if(children.size() > 2 && children[2]) {
                    Value ret = children[2]->evaluate(table);
                    if(ret.isReturn) return ret;
                }
            }
            return Value();
        }

        if (nodeType == NODE_WHILE) {
            while (children[0]->evaluate(table).bVal) {
                Value ret = children[1]->evaluate(table);
                if(ret.isReturn) return ret;
            }
            return Value();
        }

        if (nodeType == NODE_CONST) return constVal;

        if (nodeType == NODE_ID) {
            SymbolInfo* info = table->lookup(label);
            if (info) {
                if (info->type == "int") return Value(stoi(info->value == "" ? "0" : info->value));
                if (info->type == "float") return Value(stof(info->value == "" ? "0.0" : info->value));
                if (info->type == "bool") return Value(info->value == "true");
                if (info->type == "string") return Value(info->value);
            }
            return Value(); 
        }

        if (nodeType == NODE_OTHER) {
            if (exprType == "int") return Value(0);
            return Value("");
        }

        if (nodeType == NODE_ASSIGN) {
            Value res = right->evaluate(table);
            SymbolInfo* info = table->lookup(left->label);
            if (info) {
                if (res.type == "int") info->value = to_string(res.iVal);
                else if (res.type == "float") info->value = to_string(res.fVal);
                else if (res.type == "bool") info->value = res.bVal ? "true" : "false";
                else if (res.type == "string") info->value = res.sVal;
            }
            return res;
        }

        if (nodeType == NODE_PRINT) {
            Value res = left->evaluate(table);
            res.print();
            cout << endl;
            return res;
        }

        Value lVal = (left) ? left->evaluate(table) : Value();
        Value rVal = (right) ? right->evaluate(table) : Value();
        
        if (label == "+") {
            if (exprType == "int") return Value(lVal.iVal + rVal.iVal);
            if (exprType == "string") return Value(lVal.sVal + rVal.sVal); 
            return Value(lVal.fVal + rVal.fVal);
        }
        if (label == "-") {
            if (exprType == "int") return Value(lVal.iVal - rVal.iVal);
            return Value(lVal.fVal - rVal.fVal);
        }
        if (label == "*") {
             if (exprType == "int") return Value(lVal.iVal * rVal.iVal);
             return Value(lVal.fVal * rVal.fVal);
        }
        if (label == "/") {
            if (exprType == "int") return (rVal.iVal != 0) ? Value(lVal.iVal / rVal.iVal) : Value(0);
            return (rVal.fVal != 0.0) ? Value(lVal.fVal / rVal.fVal) : Value(0.0f);
        }
        if (label == "%") {
            return (rVal.iVal != 0) ? Value(lVal.iVal % rVal.iVal) : Value(0);
        }

        if (label == "<") {
            if (lVal.type == "float" || rVal.type == "float") return Value(lVal.fVal < rVal.fVal);
            return Value(lVal.iVal < rVal.iVal);
        }
        if (label == ">") {
            if (lVal.type == "float" || rVal.type == "float") return Value(lVal.fVal > rVal.fVal);
            return Value(lVal.iVal > rVal.iVal);
        }
        if (label == "<=") {
            if (lVal.type == "float" || rVal.type == "float") return Value(lVal.fVal <= rVal.fVal);
            return Value(lVal.iVal <= rVal.iVal);
        }
        if (label == ">=") {
            if (lVal.type == "float" || rVal.type == "float") return Value(lVal.fVal >= rVal.fVal);
            return Value(lVal.iVal >= rVal.iVal);
        }
        if (label == "==") {
            if (lVal.type == "bool") return Value(lVal.bVal == rVal.bVal);
            if (lVal.type == "float" || rVal.type == "float") return Value(lVal.fVal == rVal.fVal);
            if (lVal.type == "string") return Value(lVal.sVal == rVal.sVal);
            return Value(lVal.iVal == rVal.iVal);
        }
        if (label == "!=") {
            if (lVal.type == "bool") return Value(lVal.bVal != rVal.bVal);
            if (lVal.type == "float" || rVal.type == "float") return Value(lVal.fVal != rVal.fVal);
            if (lVal.type == "string") return Value(lVal.sVal != rVal.sVal);
            return Value(lVal.iVal != rVal.iVal);
        }

        if (label == "&&") return Value(lVal.bVal && rVal.bVal);
        if (label == "||") return Value(lVal.bVal || rVal.bVal);
        if (label == "!") return Value(!lVal.bVal);

        return Value();
    }
};

#endif
